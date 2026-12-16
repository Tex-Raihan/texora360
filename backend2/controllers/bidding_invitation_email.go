package controllers

import (
	"log"
	"net/url"
	"strconv"
	"strings"
	"time"

	"gorm.io/gorm"

	"backend2/internal/sourcing"
	"backend2/models"
	"backend2/utils"
)

// bidding_invitation_email.go emails the suppliers invited to a bid when it
// goes live — launched from Launch Bidding (create or POST /launch, which is
// also how a re-bid goes out again) or reaching its scheduled start
// (AdvanceBidding). Every invited supplier whose Business Configuration is in
// the Item Category of one of the bid's lines gets one: the approved external
// suppliers matched by category (sourcing.InviteMatching) and the ones Source
// added by hand, internal ones included. Its link opens the bid in the
// supplier portal (bidInvitationLink); a supplier who isn't signed in signs
// in first and then lands on it.

// sendBidInvitationEmail delivers one invitation. A var so tests can stub
// SMTP (export_test.go).
var sendBidInvitationEmail = utils.SendBidInvitationEmail

// bidInvitationLink is where an invitation's button leads in the supplier
// portal (texora_supplier's lib/supplier_paths.dart): for an internal
// supplier — whose offer Source keys in — the bid on Active Bidding
// (activeBiddingDetails, by its code); for an external one, the bid on
// Waiting for Bidding (bidDetails, by its id), to join or opt out.
func bidInvitationLink(e *models.BiddingEvent, supplierType string) string {
	if supplierType == models.SupplierTypeInternal {
		return supplierPortalURL() + "/index.html#/supplier/active-bidding/details?id=" + url.QueryEscape(e.Code)
	}
	return supplierPortalURL() + "/index.html#/supplier/waiting-for-bidding/details?id=" + strconv.FormatUint(uint64(e.ID), 10)
}

// mailBidInvitations emails every supplier invited to event eventID, if it
// is live: approved (CEO-approved) suppliers with an email, a Business
// Configuration row in one of the lines' Item Category, who have not opted
// out of the bid. It runs after the change is saved; the reads are
// quick and the sending happens off the request path, so a mail problem is
// only logged.
func mailBidInvitations(db *gorm.DB, eventID uint) {
	mailBidSuppliers(db, eventID, "bid invitation", sendBidInvitationEmail)
}

// mailBidClosingReminders emails the same suppliers as mailBidInvitations
// that live event eventID closes in about bidClosingReminderLead.
func mailBidClosingReminders(db *gorm.DB, eventID uint) {
	mailBidSuppliers(db, eventID, "bid closing reminder", sendBidClosingReminderEmail)
}

// mailBidSuppliers sends what (one email per supplier, with send) to the
// suppliers of live event eventID (bidEmails); a problem is only logged.
func mailBidSuppliers(db *gorm.DB, eventID uint, what string, send func(string, utils.BidInvitation) error) {
	emails, err := bidEmails(db, eventID)
	if err != nil {
		log.Printf("bidding event %d: %s emails not sent: %v", eventID, what, err)
		return
	}
	for _, m := range emails {
		sendMailAsync(what, func() error { return send(m.email, m.inv) })
	}
}

// bidEmail is one supplier's email about a bid.
type bidEmail struct {
	email string
	inv   utils.BidInvitation
}

// bidEmails is who event eventID's emails go to, if it is live: its invited,
// approved suppliers with an email and a Business Configuration row in one
// of the lines' Item Category (or, for a bid of verified lines, named by the
// buyer profile) who have not opted out, each with its link.
func bidEmails(db *gorm.DB, eventID uint) ([]bidEmail, error) {
	var e models.BiddingEvent
	if err := db.First(&e, eventID).Error; err != nil {
		return nil, err
	}
	if e.Status != models.BiddingStatusLive {
		return nil, nil
	}
	byEvent, err := sourcing.EventLines(db, []uint{eventID})
	if err != nil {
		return nil, err
	}
	lines := byEvent[eventID]
	itemIDs := make([]uint, 0, len(lines))
	for _, l := range lines {
		itemIDs = append(itemIDs, l.ItemID)
	}
	// Only suppliers dealing in one of the lines' Item Category, internal or
	// external (approved ones: SuppliersForItems reads active suppliers).
	inCategory, err := sourcing.SuppliersForItems(db, itemIDs, "")
	if err != nil {
		return nil, err
	}
	matches := make(map[uint]bool, len(inCategory))
	for _, id := range inCategory {
		matches[id] = true
	}
	// A bid of verified lines goes to the buyer profile's suppliers, who
	// are invited whatever their Business Configuration
	// (sourcing.InviteMatching): they get the emails too.
	mode, nominated, err := sourcing.EventInviteMode(db, eventID)
	if err != nil {
		return nil, err
	}
	if mode == sourcing.InviteModeNominatedOnly {
		for _, id := range nominated {
			matches[id] = true
		}
	}
	invites, err := sourcing.EventInvites(db, eventID)
	if err != nil {
		return nil, err
	}
	ids := make([]uint, 0, len(invites))
	for _, inv := range invites {
		if inv.OptedOutAt == nil && matches[inv.SupplierID] {
			ids = append(ids, inv.SupplierID)
		}
	}
	if len(ids) == 0 {
		return nil, nil
	}
	var suppliers []models.Supplier
	if err := db.Select("id", "supplier_name", "email", "supplier_type").
		Where("id IN ? AND status = ?", ids, models.SupplierStatusActive).
		Order("id ASC").Find(&suppliers).Error; err != nil {
		return nil, err
	}
	items := bidInvitationItems(lines)
	var out []bidEmail
	for _, s := range suppliers {
		email := strings.ToLower(strings.TrimSpace(s.Email))
		if email == "" {
			continue
		}
		out = append(out, bidEmail{email: email, inv: utils.BidInvitation{
			SupplierName: s.SupplierName, BidCode: e.Code, Items: items, Deadline: e.EndAt,
			Link: bidInvitationLink(&e, s.SupplierType),
		}})
	}
	return out, nil
}

// bidClosingReminderLead is how long before a bid's end its suppliers get
// the closing reminder.
const bidClosingReminderLead = 2 * time.Hour

// sendBidClosingReminderEmail delivers one closing reminder. A var so tests
// can stub SMTP (export_test.go).
var sendBidClosingReminderEmail = utils.SendBidClosingReminderEmail

// remindClosingBids emails the suppliers of every live, running (not
// paused) bid that ends within bidClosingReminderLead of now and hasn't
// been reminded this round. Each bid is claimed first (ending_reminder_at),
// so it is reminded once even with several servers running the job.
func remindClosingBids(db *gorm.DB, now time.Time) error {
	var due []models.BiddingEvent
	if err := db.Select("id").
		Where("status = ? AND paused_at IS NULL AND ending_reminder_at IS NULL AND end_at > ? AND end_at <= ?",
			models.BiddingStatusLive, now, now.Add(bidClosingReminderLead)).
		Find(&due).Error; err != nil {
		return err
	}
	for _, e := range due {
		res := db.Model(&models.BiddingEvent{}).
			Where("id = ? AND ending_reminder_at IS NULL", e.ID).
			UpdateColumn("ending_reminder_at", now)
		if res.Error != nil {
			return res.Error
		}
		if res.RowsAffected == 1 {
			mailBidClosingReminders(db, e.ID)
		}
	}
	return nil
}

// bidInvitationItems is the bid's lines as the email lists them: the item
// name with its cost sheet section, each once.
func bidInvitationItems(lines []sourcing.EventLine) []string {
	out := []string{}
	seen := map[string]bool{}
	for _, l := range lines {
		item := strings.TrimSpace(l.ItemName)
		if item == "" {
			item = l.Usn
		}
		// A Revision Log new item's own category isn't a section name.
		if l.Category != string(models.ItemCategoryRevisionNew) && item != "" {
			if label := sourcing.SectionLabel(l.Category); label != "" {
				item += " (" + label + ")"
			}
		}
		if item == "" || seen[strings.ToLower(item)] {
			continue
		}
		seen[strings.ToLower(item)] = true
		out = append(out, item)
	}
	return out
}
