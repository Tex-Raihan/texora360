package activity

// format.go turns a Result into the one-line sentence an activity feed
// shows ("Esrat Jahan updated status from 'Pending' to 'Approved' and
// updated Items (3 changes)"). It is the useful half of backend's
// FormatChanges (backend/controllers/activity_controller.go) — the friendly
// field names, the added/removed/updated wording, the "A, B and C" joining
// — rewritten to work off real change data instead of a hard-coded
// whitelist that dropped everything but Status, and without that version's
// fmt.Printf("DEBUG: ...") on every branch.
//
// The sentence is a convenience for display only: the full detail always
// lives in Result.Changes, which is what a client should render a diff
// view from.

import (
	"fmt"
	"sort"
	"strings"
	"unicode"
)

// Mutation actions, matching dbmodel.GenericService's hook and
// sse_publish.go's ChangeEvent.Action vocabulary.
const (
	ActionCreate = "create"
	ActionUpdate = "update"
	ActionPatch  = "patch"
	ActionDelete = "delete"
	// ActionComment is a row a user wrote rather than one a mutation
	// produced — a comment, or a reply to any row (see models.Activity.ParentID).
	ActionComment = "comment"
	// ActionMessage is a cost-sheet chat message. Its activity row contains
	// only the feed sentence; the chat table remains the sole body store.
	ActionMessage = "message"
)

// displayNames maps a record's JSON field name to the label the frontend
// uses for it, so a message reads in the user's vocabulary rather than the
// schema's. Ported from backend's fieldDisplayNames and re-keyed onto
// backend2's JSON names (backend keyed on Go field names, which the
// frontend never sees). Anything absent falls back to humanize().
var displayNames = map[string]string{
	"orderbreak":     "Order Break Down",
	"itemSets":       "Item Sets",
	"feasibility":    "Feasibility",
	"feasibilitySub": "Feasibility",
	"fileApprovals":  "File Approvals",
	"assignedUsers":  "Assigned Users",
	"items":          "Items",
	"activities":     "Activities",
	"financials":     "Financials",
	"approvals":      "Approvals",
	"images":         "Images",
	"orderNo":        "Order No",
	"salesContract":  "Sales Contract",
	"qrCodeUrl":      "QR Code",
	"publicId":       "Public ID",
	"childId":        "Child ID",
	"orderBookId":    "Order Book",
	"mis":            "Subcontracting",
	"usn":            "USN",
	"cm":             "CM",
	"fob":            "FOB",
	"pl":             "P&L",
	"masterLc":       "Master LC",
}

// Label is the display name for one JSON field name.
func Label(field string) string {
	if name, ok := displayNames[field]; ok {
		return name
	}
	return humanize(field)
}

// Message is the sentence describing one mutation. actor is who did it,
// action is create/update/patch/delete, entity is the record's display
// name ("cost sheet", "item"). An empty actor reads as "Someone".
func Message(actor, action, entity string, r Result) string {
	if actor = strings.TrimSpace(actor); actor == "" {
		actor = "Someone"
	}
	if entity == "" {
		entity = "record"
	}

	switch action {
	case ActionCreate:
		return fmt.Sprintf("%s created %s", actor, entity)
	case ActionDelete:
		return fmt.Sprintf("%s deleted %s", actor, entity)
	}

	parts := describe(r)
	if len(parts) == 0 {
		// A write that changed nothing recordable (only housekeeping
		// columns) still gets a sentence, since the caller may have chosen
		// to log it anyway.
		return fmt.Sprintf("%s updated %s", actor, entity)
	}
	return fmt.Sprintf("%s %s", actor, joinParts(parts))
}

// describe turns the change list into one phrase per top-level field, in
// the order those fields first appear in the diff. A single scalar change
// gets its values spelled out ("updated status from 'Pending' to
// 'Approved'"); a field whose nested rows changed gets a count instead
// ("updated Items (3 changes)"), because spelling out every leaf of a grid
// would produce a paragraph, and the full list is in Changes anyway.
func describe(r Result) []string {
	type group struct {
		field   string
		changes []Change
	}
	var groups []*group
	byField := map[string]*group{}
	for _, c := range r.Changes {
		root := rootField(c.Path)
		g, ok := byField[root]
		if !ok {
			g = &group{field: root}
			byField[root] = g
			groups = append(groups, g)
		}
		g.changes = append(g.changes, c)
	}

	parts := make([]string, 0, len(groups))
	for _, g := range groups {
		label := Label(g.field)
		if len(g.changes) == 1 && g.changes[0].Path == g.field {
			parts = append(parts, scalarPhrase(label, g.changes[0]))
			continue
		}
		parts = append(parts, fmt.Sprintf("%s %s (%s)", groupAction(g.changes), label, countPhrase(len(g.changes))))
	}
	if r.Overflow > 0 {
		parts = append(parts, fmt.Sprintf("and %d more change%s", r.Overflow, plural(r.Overflow)))
	}
	return parts
}

// scalarPhrase spells out a single top-level scalar change. Only an update
// names both sides — "added label 'A4'" and "removed label" read better
// than "updated label from an empty value to 'A4'", which is what backend produced.
func scalarPhrase(label string, c Change) string {
	switch c.Action {
	case ActionAdded:
		return fmt.Sprintf("added %s %s", label, quote(c.NewValue))
	case ActionRemoved:
		return fmt.Sprintf("removed %s", label)
	default:
		return fmt.Sprintf("updated %s from %s to %s", label, quote(c.OldValue), quote(c.NewValue))
	}
}

// groupAction collapses a group of changes to one verb: added/removed when
// every change in it agrees, updated otherwise.
func groupAction(changes []Change) string {
	action := changes[0].Action
	for _, c := range changes[1:] {
		if c.Action != action {
			return ActionUpdated
		}
	}
	return action
}

func countPhrase(n int) string {
	return fmt.Sprintf("%d change%s", n, plural(n))
}

func plural(n int) string {
	if n == 1 {
		return ""
	}
	return "s"
}

// joinParts is backend's "a", "a and b", "a, b and c" joining.
func joinParts(parts []string) string {
	switch len(parts) {
	case 1:
		return parts[0]
	case 2:
		return parts[0] + " and " + parts[1]
	default:
		return strings.Join(parts[:len(parts)-1], ", ") + " and " + parts[len(parts)-1]
	}
}

// rootField is the top-level field a change path belongs to:
// "items[id=3].usn" -> "items", "order.status" -> "order".
func rootField(path string) string {
	if i := strings.IndexAny(path, ".["); i >= 0 {
		return path[:i]
	}
	return path
}

func quote(v any) string {
	if v == nil {
		return "''"
	}
	if s, ok := v.(string); ok {
		return "'" + s + "'"
	}
	return fmt.Sprintf("'%v'", v)
}

// humanize turns a camelCase JSON name into spaced words with an initial
// capital: "salesContract" -> "Sales Contract", "qty" -> "Qty". Runs of
// capitals are kept together ("perPcsCM" -> "Per Pcs CM") so an acronym
// isn't split letter by letter.
func humanize(field string) string {
	if field == "" {
		return ""
	}
	var b strings.Builder
	runes := []rune(field)
	startOfWord := false // set by a separator, so snake_case words capitalize too
	for i, r := range runes {
		switch {
		case r == '_' || r == '-':
			b.WriteRune(' ')
			startOfWord = true
			continue
		case i == 0 || startOfWord:
			b.WriteRune(unicode.ToUpper(r))
			startOfWord = false
			continue
		}
		prev := runes[i-1]
		startsWord := unicode.IsUpper(r) && !unicode.IsUpper(prev)
		endsAcronym := unicode.IsUpper(prev) && unicode.IsUpper(r) && i+1 < len(runes) && unicode.IsLower(runes[i+1])
		startsNumber := unicode.IsDigit(r) && !unicode.IsDigit(prev)
		if startsWord || endsAcronym || startsNumber {
			b.WriteRune(' ')
		}
		b.WriteRune(r)
	}
	return b.String()
}

// Fields lists the distinct top-level fields a diff touched, sorted — a
// compact summary a client can filter or badge on without reading the whole
// change list.
func Fields(r Result) []string {
	seen := map[string]bool{}
	out := make([]string, 0, len(r.Changes))
	for _, c := range r.Changes {
		root := rootField(c.Path)
		if root == "" || seen[root] {
			continue
		}
		seen[root] = true
		out = append(out, root)
	}
	sort.Strings(out)
	return out
}
