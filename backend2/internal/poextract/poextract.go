// Package poextract backs the New Order page's "Auto Extract" button: it
// sends a buyer's PO sheet (PDF, image, or CSV text the frontend converted
// from Excel) to Google Gemini and gets back the sizes, colours and per-PO
// header fields + colour x size quantities the Add PO tables need.
//
// Gemini is called over its plain REST API (no SDK dependency) with a
// response schema, so the model has to answer in exactly the JSON shape
// below instead of free text. The API key never leaves the server — it is
// read from GEMINI_API_KEY on every call, so setting it in .env and
// restarting is all that's needed to switch the feature on.
package poextract

import (
	"bytes"
	"context"
	"encoding/base64"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"net/http"
	"os"
	"strings"
	"time"
)

// ErrNotConfigured is returned when GEMINI_API_KEY is empty.
var ErrNotConfigured = errors.New("poextract: GEMINI_API_KEY is not set")

const defaultModel = "gemini-3.8-flash"

const apiBase = "https://generativelanguage.googleapis.com/v1beta/models/"

// A large PO sheet (many items x sizes x deliveries) can take Gemini a few
// minutes to answer. The caller's context is the real limit (the Auto
// Extract job allows 5 minutes); this is only a backstop.
var httpClient = &http.Client{Timeout: 5 * time.Minute}

// Input is one file to extract from. Exactly one of Data (sent inline with
// MimeType, e.g. application/pdf or image/png) or Text (CSV/plain text) is
// used.
type Input struct {
	Data     []byte
	MimeType string
	Text     string

	// Hints the model maps its answers onto, so the values land on options
	// the form's dropdowns actually offer: the size popup's sizes and the
	// selected buyer's shipping destinations.
	AllowedSizes        []string
	AllowedDestinations []string

	// The buyer selected on the form (and its brands, which a PO is often
	// issued under instead), so the model can say whether the file belongs
	// to that buyer — see Result.BuyerMatch.
	ExpectedBuyer       string
	ExpectedBuyerBrands []string
}

// Result.BuyerMatch values. Empty when no ExpectedBuyer was given.
const (
	BuyerMatch    = "match"
	BuyerMismatch = "mismatch"
	BuyerNotFound = "not_found"
)

// Line is one colour/size quantity of a PO. Size is empty when the file
// only gives a colour-wise total.
//
// Item is the item code/style/article of the PO row the line comes from
// (or that row's serial number when it has none). It keeps two rows of the
// same colour apart — e.g. two item codes both in "PINK" stay two colour
// rows, each with its own quantities, instead of being merged.
type Line struct {
	Colour string `json:"colour"`
	Item   string `json:"item"`
	Size   string `json:"size"`
	Qty    int    `json:"qty"`
}

// PurchaseOrder is one PO found in the file. ShipDate/PCD are YYYY-MM-DD or
// empty; PCD is always derived from ShipDate (see oneMonthBefore), never
// read from the file.
type PurchaseOrder struct {
	PoNumber    string `json:"poNumber"`
	Destination string `json:"destination"`
	ShipDate    string `json:"shipDate"`
	PCD         string `json:"pcd"`
	Lines       []Line `json:"lines"`
}

// Result is what the Auto Extract endpoint returns.
type Result struct {
	// BuyerName is the buyer as written in the file; BuyerMatch says whether
	// it is Input.ExpectedBuyer (one of the Buyer* constants).
	BuyerName      string          `json:"buyerName"`
	BuyerMatch     string          `json:"buyerMatch"`
	Sizes          []string        `json:"sizes"`
	Colours        []string        `json:"colours"`
	PurchaseOrders []PurchaseOrder `json:"purchaseOrders"`
}

const systemPrompt = `You read garment-industry buyer purchase orders (PO sheets) and extract booking data.
Files come from many different buyers, so layouts and labels vary. Find the meaning, not a fixed label:
- PO number: "PO", "PO No", "Purchase Order", "Order No", "PO#".
- Ship date: "Ship Date", "Ex-Factory", "ExFty", "ETD", "Delivery Date", "Shipment Date", "Handover Date". If a ship window is given, use its first date.
- Destination: the ship-to country/port/warehouse ("Destination", "Ship To", "Final Destination", "Port of Discharge", "Country").
- Sizes: the size columns of the quantity breakdown (e.g. XS S M L XL, 28 30 32, 2T 3T).
- Colours: the colour/colorway rows of the quantity breakdown (use the colour name; drop pure colour codes when a name is present).
- Buyer: the customer company or brand that issued the PO ("Buyer", "Customer", "Bill To", "Sold To", the letterhead/logo). Never the supplier, vendor, manufacturer or factory the PO is addressed to.
Rules:
- buyerName is the buyer exactly as written in the file, or empty if the file never names one.
- When an expected buyer is given, set buyerMatch to "match" if the file's buyer is that buyer or one of its brands (ignore case, spacing, punctuation and suffixes like Ltd/Inc/GmbH), "mismatch" if the file clearly names a different buyer, and "not_found" if the file does not name a buyer.
- Return every PO in the file as its own entry. If the file has one PO, return one entry.
- Preserve the left-to-right order of size columns in the source for each PO. In the top-level sizes array, list sizes in first-seen order across POs; never alphabetize or numerically sort them.
- For each PO return one line per colour x size with its quantity in pieces. Skip zero/blank cells. Never include total/subtotal rows or columns as a colour or size.
- Every line carries "item": the item code / style no. / article / SKU of the row it comes from, exactly as written; if the row has none, use the row's serial number (S.No) or its position in the table ("1", "2", ...). All lines of one row share the same item.
- The same colour can appear on several item rows of one PO (e.g. two different item codes both in "PINK"). Return the lines of EVERY such row, each with its own item — never skip, merge, sum or de-duplicate a row because its colour already appeared.
- If the file only gives a quantity per colour (no size breakdown), return those lines with an empty size.
- Dates must be YYYY-MM-DD. Work out day/month order from the rest of the document; leave empty if no date is found.
- When an allowed list is given, return the exact allowed value that means the same thing (e.g. "X-Large" -> "XL", "Small" -> "S"); if nothing matches, return the value as written in the file.
- Never invent values. Leave a field empty when the file does not contain it.`

// responseSchema forces Gemini's answer into Result's shape (minus PCD,
// which is computed here, not extracted).
var responseSchema = map[string]any{
	"type": "OBJECT",
	"properties": map[string]any{
		"buyerName": map[string]any{"type": "STRING"},
		"buyerMatch": map[string]any{
			"type": "STRING",
			"enum": []string{BuyerMatch, BuyerMismatch, BuyerNotFound},
		},
		"sizes":   map[string]any{"type": "ARRAY", "items": map[string]any{"type": "STRING"}},
		"colours": map[string]any{"type": "ARRAY", "items": map[string]any{"type": "STRING"}},
		"purchaseOrders": map[string]any{
			"type": "ARRAY",
			"items": map[string]any{
				"type": "OBJECT",
				"properties": map[string]any{
					"poNumber":    map[string]any{"type": "STRING"},
					"destination": map[string]any{"type": "STRING"},
					"shipDate":    map[string]any{"type": "STRING", "description": "YYYY-MM-DD or empty"},
					"lines": map[string]any{
						"type": "ARRAY",
						"items": map[string]any{
							"type": "OBJECT",
							"properties": map[string]any{
								"colour": map[string]any{"type": "STRING"},
								"item":   map[string]any{"type": "STRING", "description": "item code/style of the row, or its serial number"},
								"size":   map[string]any{"type": "STRING"},
								"qty":    map[string]any{"type": "INTEGER"},
							},
							"required": []string{"colour", "item", "size", "qty"},
						},
					},
				},
				"required": []string{"poNumber", "destination", "shipDate", "lines"},
			},
		},
	},
	"required": []string{"buyerName", "buyerMatch", "sizes", "colours", "purchaseOrders"},
}

// Extract sends in to Gemini and returns the cleaned-up result.
func Extract(ctx context.Context, in Input) (*Result, error) {
	apiKey := strings.TrimSpace(os.Getenv("GEMINI_API_KEY"))
	if apiKey == "" {
		return nil, ErrNotConfigured
	}
	model := strings.TrimSpace(os.Getenv("GEMINI_MODEL"))
	if model == "" {
		model = defaultModel
	}

	var parts []map[string]any
	if in.Text != "" {
		parts = append(parts, map[string]any{"text": "PO sheet contents (CSV, one block per worksheet):\n" + in.Text})
	} else {
		parts = append(parts, map[string]any{"inlineData": map[string]any{
			"mimeType": in.MimeType,
			"data":     base64.StdEncoding.EncodeToString(in.Data),
		}})
	}
	parts = append(parts, map[string]any{"text": userPrompt(in)})

	body, err := json.Marshal(map[string]any{
		"systemInstruction": map[string]any{"parts": []map[string]any{{"text": systemPrompt}}},
		"contents":          []map[string]any{{"role": "user", "parts": parts}},
		"generationConfig": map[string]any{
			"temperature":      0,
			"responseMimeType": "application/json",
			"responseSchema":   responseSchema,
		},
	})
	if err != nil {
		return nil, err
	}

	req, err := http.NewRequestWithContext(ctx, http.MethodPost, apiBase+model+":generateContent", bytes.NewReader(body))
	if err != nil {
		return nil, err
	}
	req.Header.Set("Content-Type", "application/json")
	req.Header.Set("x-goog-api-key", apiKey)

	resp, err := httpClient.Do(req)
	if err != nil {
		return nil, fmt.Errorf("poextract: gemini request: %w", err)
	}
	defer resp.Body.Close()
	raw, err := io.ReadAll(resp.Body)
	if err != nil {
		return nil, fmt.Errorf("poextract: read gemini response: %w", err)
	}

	var decoded struct {
		Candidates []struct {
			Content struct {
				Parts []struct {
					Text string `json:"text"`
				} `json:"parts"`
			} `json:"content"`
		} `json:"candidates"`
		Error *struct {
			Message string `json:"message"`
		} `json:"error"`
	}
	if err := json.Unmarshal(raw, &decoded); err != nil {
		return nil, fmt.Errorf("poextract: gemini status %d: undecodable body", resp.StatusCode)
	}
	if resp.StatusCode != http.StatusOK {
		msg := "unknown error"
		if decoded.Error != nil {
			msg = decoded.Error.Message
		}
		return nil, fmt.Errorf("poextract: gemini status %d: %s", resp.StatusCode, msg)
	}
	if len(decoded.Candidates) == 0 {
		return nil, errors.New("poextract: gemini returned no candidates")
	}
	var text strings.Builder
	for _, p := range decoded.Candidates[0].Content.Parts {
		text.WriteString(p.Text)
	}

	var result Result
	if err := json.Unmarshal([]byte(text.String()), &result); err != nil {
		return nil, fmt.Errorf("poextract: gemini answer is not valid JSON: %w", err)
	}
	normalize(&result, in.ExpectedBuyer != "")
	return &result, nil
}

func userPrompt(in Input) string {
	var b strings.Builder
	b.WriteString("Extract the sizes, colours and purchase orders from this PO sheet.")
	if len(in.AllowedSizes) > 0 {
		b.WriteString("\nAllowed sizes: " + strings.Join(in.AllowedSizes, ", "))
	}
	if len(in.AllowedDestinations) > 0 {
		b.WriteString("\nAllowed destinations: " + strings.Join(in.AllowedDestinations, ", "))
	}
	if in.ExpectedBuyer != "" {
		b.WriteString("\nExpected buyer: " + in.ExpectedBuyer)
		if len(in.ExpectedBuyerBrands) > 0 {
			b.WriteString(" (its brands: " + strings.Join(in.ExpectedBuyerBrands, ", ") + ")")
		}
	}
	return b.String()
}

// normalize trims every value, drops empty/zero lines, validates dates,
// fills PCD from the ship date, and makes sure every size/colour used by a
// line also appears in the top-level lists (in first-seen order). With
// buyerChecked false BuyerMatch is cleared; otherwise anything outside the
// Buyer* constants becomes BuyerNotFound.
func normalize(r *Result, buyerChecked bool) {
	r.BuyerName = strings.TrimSpace(r.BuyerName)
	switch {
	case !buyerChecked:
		r.BuyerMatch = ""
	case r.BuyerMatch != BuyerMatch && r.BuyerMatch != BuyerMismatch:
		r.BuyerMatch = BuyerNotFound
	}

	sizes := newOrderedSet(r.Sizes)
	colours := newOrderedSet(r.Colours)

	pos := r.PurchaseOrders[:0]
	for _, po := range r.PurchaseOrders {
		po.PoNumber = strings.TrimSpace(po.PoNumber)
		po.Destination = strings.TrimSpace(po.Destination)
		ship, ok := parseDate(po.ShipDate)
		po.ShipDate, po.PCD = "", ""
		if ok {
			po.ShipDate = ship.Format(dateLayout)
			po.PCD = oneMonthBefore(ship).Format(dateLayout)
		}

		// The same colour on several item rows of one PO (two item codes
		// both in "PINK", say) stays separate: Item tells the rows apart.
		// Only a line repeated for the same colour, item and size (matched
		// ignoring case) is summed into one.
		lines := po.Lines[:0]
		lineIndex := map[string]int{}
		for _, l := range po.Lines {
			l.Colour = strings.TrimSpace(l.Colour)
			l.Item = strings.TrimSpace(l.Item)
			l.Size = strings.TrimSpace(l.Size)
			if l.Colour == "" || l.Qty <= 0 {
				continue
			}
			colours.add(l.Colour)
			if l.Size != "" {
				sizes.add(l.Size)
			}
			key := strings.ToLower(l.Colour) + "\x00" + strings.ToLower(l.Item) + "\x00" + strings.ToLower(l.Size)
			if i, ok := lineIndex[key]; ok {
				lines[i].Qty += l.Qty
				continue
			}
			lineIndex[key] = len(lines)
			lines = append(lines, l)
		}
		po.Lines = lines

		if po.PoNumber == "" && len(po.Lines) == 0 {
			continue
		}
		pos = append(pos, po)
	}

	r.PurchaseOrders = pos
	r.Sizes = sizes.items
	r.Colours = colours.items
}

const dateLayout = "2006-01-02"

// parseDate accepts the YYYY-MM-DD the schema asks for, plus a couple of
// near-misses the model occasionally returns anyway.
func parseDate(s string) (time.Time, bool) {
	s = strings.TrimSpace(s)
	for _, layout := range []string{dateLayout, "2006/01/02", time.RFC3339} {
		if t, err := time.Parse(layout, s); err == nil {
			return t, true
		}
	}
	return time.Time{}, false
}

// oneMonthBefore is the PCD rule: the same day one month before the ship
// date (2026-11-10 -> 2026-10-10), clamped to the previous month's last day
// when it is shorter (2026-03-31 -> 2026-02-28) instead of rolling over
// the way time.AddDate(0, -1, 0) would.
func oneMonthBefore(t time.Time) time.Time {
	firstOfPrev := time.Date(t.Year(), t.Month()-1, 1, 0, 0, 0, 0, time.UTC)
	lastDay := firstOfPrev.AddDate(0, 1, -1).Day()
	day := t.Day()
	if day > lastDay {
		day = lastDay
	}
	return time.Date(firstOfPrev.Year(), firstOfPrev.Month(), day, 0, 0, 0, 0, time.UTC)
}

type orderedSet struct {
	items []string
	seen  map[string]bool
}

func newOrderedSet(values []string) *orderedSet {
	s := &orderedSet{items: []string{}, seen: map[string]bool{}}
	for _, v := range values {
		s.add(strings.TrimSpace(v))
	}
	return s
}

func (s *orderedSet) add(v string) {
	key := strings.ToLower(v)
	if v == "" || s.seen[key] {
		return
	}
	s.seen[key] = true
	s.items = append(s.items, v)
}
