package controllers

import (
	"context"
	"crypto/rand"
	"encoding/hex"
	"log"
	"net/http"
	"sync"
	"time"

	"github.com/gin-gonic/gin"

	"backend2/internal/platform/authz"
	"backend2/internal/platform/httpx"
)

// Auto Extract as a background job. Gemini can take well over a minute on a
// large PO sheet (many items x sizes x deliveries), longer than a reverse
// proxy usually keeps a request open (nginx's proxy_read_timeout is 60s by
// default). The proxy then answers with an HTML 504 page and the app can
// only say "Auto Extract failed". So the app starts a job here — the request
// returns at once with a job id — and polls GetAutoExtractJob with short
// requests until the result is ready. No request stays open long enough to
// time out.
//
// Jobs live in memory: fine for the single backend2 process. Running
// several replicas behind a load balancer would need sticky sessions or a
// shared store.

const (
	// How long one extraction may run. Generous: the job runs outside any
	// request, so nothing else cuts it off.
	autoExtractJobTimeout = 5 * time.Minute
	// How long a finished job's result is kept for the app to collect.
	autoExtractJobTTL = 15 * time.Minute
)

type autoExtractJobStatus string

const (
	autoExtractJobRunning autoExtractJobStatus = "running"
	autoExtractJobDone    autoExtractJobStatus = "done"
	autoExtractJobFailed  autoExtractJobStatus = "failed"
)

type autoExtractJob struct {
	ownerID   uint
	status    autoExtractJobStatus
	result    *autoExtractResponse
	failure   *autoExtractFailure
	startedAt time.Time
}

var autoExtractJobs = struct {
	sync.Mutex
	byID map[string]*autoExtractJob
}{byID: map[string]*autoExtractJob{}}

// autoExtractJobView is the GET /orderbook/auto-extract/jobs/:id body.
type autoExtractJobView struct {
	Status autoExtractJobStatus `json:"status"`
	Result *autoExtractResponse `json:"result,omitempty"`
	Error  *autoExtractFailure  `json:"error,omitempty"`
}

// StartAutoExtractJob handles POST /orderbook/auto-extract/jobs — same
// multipart fields as AutoExtractPoSheet. It validates the file, starts the
// extraction in the background and answers 202 {"jobId": "..."} right away.
func StartAutoExtractJob(c *gin.Context) {
	req, ok := parseAutoExtractRequest(c)
	if !ok {
		return
	}
	id, err := newAutoExtractJobID()
	if err != nil {
		httpx.Fail(c, http.StatusInternalServerError, "auto_extract_failed", "could not start Auto Extract — please try again")
		return
	}

	job := &autoExtractJob{
		ownerID:   autoExtractCallerID(c),
		status:    autoExtractJobRunning,
		startedAt: time.Now(),
	}
	autoExtractJobs.Lock()
	pruneAutoExtractJobsLocked(job.startedAt)
	autoExtractJobs.byID[id] = job
	autoExtractJobs.Unlock()

	go func() {
		ctx, cancel := context.WithTimeout(context.Background(), autoExtractJobTimeout)
		defer cancel()
		var (
			out     *autoExtractResponse
			failure *autoExtractFailure
		)
		func() {
			// A panic here would take the whole server down; report it as a
			// failed job instead.
			defer func() {
				if r := recover(); r != nil {
					log.Printf("auto extract %q: panic: %v", req.fileName, r)
					failure = &autoExtractFailure{http.StatusInternalServerError, "auto_extract_failed",
						"could not read the PO sheet — please try again or fill the form manually"}
				}
			}()
			out, failure = runAutoExtract(ctx, req)
		}()

		autoExtractJobs.Lock()
		defer autoExtractJobs.Unlock()
		if failure != nil {
			job.status, job.failure = autoExtractJobFailed, failure
		} else {
			job.status, job.result = autoExtractJobDone, out
		}
	}()

	c.JSON(http.StatusAccepted, gin.H{"jobId": id})
}

// GetAutoExtractJob handles GET /orderbook/auto-extract/jobs/:id —
// {"status": "running"}, {"status": "done", "result": {...}} (the
// AutoExtractPoSheet body), or {"status": "failed", "error": {code,
// message}}. Only the user who started the job can read it.
func GetAutoExtractJob(c *gin.Context) {
	autoExtractJobs.Lock()
	job, ok := autoExtractJobs.byID[c.Param("id")]
	var view autoExtractJobView
	if ok {
		view = autoExtractJobView{Status: job.status, Result: job.result, Error: job.failure}
	}
	autoExtractJobs.Unlock()

	if !ok || job.ownerID != autoExtractCallerID(c) {
		httpx.Fail(c, http.StatusNotFound, "not_found",
			"this Auto Extract job has expired — please run Auto Extract again")
		return
	}
	httpx.OK(c, view)
}

// pruneAutoExtractJobsLocked drops jobs past their TTL. Running jobs are
// only dropped once they're well past the extraction timeout too.
func pruneAutoExtractJobsLocked(now time.Time) {
	for id, job := range autoExtractJobs.byID {
		if now.Sub(job.startedAt) > autoExtractJobTimeout+autoExtractJobTTL {
			delete(autoExtractJobs.byID, id)
		}
	}
}

func newAutoExtractJobID() (string, error) {
	b := make([]byte, 16)
	if _, err := rand.Read(b); err != nil {
		return "", err
	}
	return hex.EncodeToString(b), nil
}

func autoExtractCallerID(c *gin.Context) uint {
	if claims, ok := authz.ClaimsFromContext(c); ok && claims != nil {
		return claims.UserID
	}
	return 0
}
