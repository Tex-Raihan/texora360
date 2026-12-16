package sourcing

import (
	"testing"
	"time"

	"github.com/stretchr/testify/require"
)

func day(y int, m time.Month, d int) time.Time { return time.Date(y, m, d, 0, 0, 0, 0, time.Local) }

func TestParseDates(t *testing.T) {
	sel, err := ParseDates("")
	require.NoError(t, err)
	require.Nil(t, sel, "no parameter: no filter")

	sel, err = ParseDates(" 2026-11-20~2026-11-22 , 2026-11-10,blank ")
	require.NoError(t, err)
	require.True(t, sel.Blank)
	require.Equal(t, []DayRange{
		{From: day(2026, 11, 10), To: day(2026, 11, 10)},
		{From: day(2026, 11, 20), To: day(2026, 11, 22)},
	}, sel.Ranges, "sorted, single days are one-day ranges")

	for _, bad := range []string{"10/11/2026", "2026-11-22~2026-11-20", "2026-13-01", "nope", ","} {
		_, err := ParseDates(bad)
		require.ErrorIs(t, err, ErrInvalidDates, bad)
	}
}

func TestDateSelectionMatch(t *testing.T) {
	sel, err := ParseDates("2026-11-10,2026-11-20~2026-11-22")
	require.NoError(t, err)

	// PCD dates arrive as text in several formats.
	require.True(t, sel.MatchPCD("2026-11-10"))
	require.True(t, sel.MatchPCD("21/11/2026"))
	require.True(t, sel.MatchPCD("22-11-2026"))
	require.False(t, sel.MatchPCD("2026-11-11"))
	require.False(t, sel.MatchPCD(""), "blank not selected")
	require.False(t, sel.MatchPCD("soon"))

	at := func(y int, m time.Month, d, h int) *time.Time {
		v := time.Date(y, m, d, h, 30, 0, 0, time.Local)
		return &v
	}
	require.True(t, sel.MatchAny(at(2026, 11, 22, 23), nil), "the whole last day")
	require.True(t, sel.MatchAny(at(2026, 11, 1, 9), at(2026, 11, 10, 9)), "any of the dates")
	require.False(t, sel.MatchAny(at(2026, 11, 23, 0)))
	require.False(t, sel.MatchAny(nil, nil))

	none, err := ParseDates("none")
	require.NoError(t, err)
	require.False(t, none.MatchPCD(""))
	require.False(t, none.MatchPCD("2026-11-10"))
	noneClause, _ := none.SQL("e.end_at")
	require.Equal(t, "1 = 0", noneClause)

	blank, err := ParseDates("blank")
	require.NoError(t, err)
	require.True(t, blank.MatchPCD(""))
	require.True(t, blank.MatchPCD("not a date"))
	require.False(t, blank.MatchPCD("2026-11-10"))
	require.True(t, blank.MatchAny(nil))

	clause, args := sel.SQL("e.start_at", "e.end_at")
	require.Equal(t, "((e.start_at >= ? AND e.start_at < ?) OR (e.start_at >= ? AND e.start_at < ?) OR "+
		"(e.end_at >= ? AND e.end_at < ?) OR (e.end_at >= ? AND e.end_at < ?))", clause)
	require.Equal(t, []any{day(2026, 11, 10), day(2026, 11, 11), day(2026, 11, 20), day(2026, 11, 23),
		day(2026, 11, 10), day(2026, 11, 11), day(2026, 11, 20), day(2026, 11, 23)}, args)
	clause, _ = blank.SQL("e.start_at", "e.end_at")
	require.Equal(t, "((e.start_at IS NULL AND e.end_at IS NULL))", clause)
}
