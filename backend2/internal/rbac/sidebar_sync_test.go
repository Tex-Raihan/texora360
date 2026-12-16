package rbac

import (
	"os"
	"path/filepath"
	"regexp"
	"sort"
	"strings"
	"testing"

	"github.com/stretchr/testify/require"
)

// navItemID matches a sidebar entry's id in the apps' nav files:
// `NavItem(` / `SupplierNavItem(` followed by `id: '...'` (dropdown children,
// NavDropdownItem, are not sidebar entries and don't match).
var (
	staffNavItemID    = regexp.MustCompile(`\bNavItem\(\s*id:\s*['"]([^'"]+)['"]`)
	supplierNavItemID = regexp.MustCompile(`\bSupplierNavItem\(\s*id:\s*['"]([^'"]+)['"]`)
	notCodeChar       = regexp.MustCompile(`[^a-z0-9]+`)
)

// appSidebarCodes reads the codes of every (not commented-out) sidebar entry
// in the Flutter nav file at path, as NavItem.sidebarCode /
// SupplierNavItem.sidebarCode build them. Skips the test when the file isn't
// there (backend2 checked out on its own).
func appSidebarCodes(t *testing.T, path string, re *regexp.Regexp, prefix string) []string {
	t.Helper()
	raw, err := os.ReadFile(path)
	if os.IsNotExist(err) {
		t.Skipf("%s not found — the Flutter apps aren't checked out next to backend2", path)
	}
	require.NoError(t, err)
	var live []string
	for _, line := range strings.Split(string(raw), "\n") {
		if !strings.HasPrefix(strings.TrimSpace(line), "//") {
			live = append(live, line)
		}
	}
	var codes []string
	for _, m := range re.FindAllStringSubmatch(strings.Join(live, "\n"), -1) {
		id := strings.Trim(notCodeChar.ReplaceAllString(strings.ToLower(m[1]), "_"), "_")
		codes = append(codes, prefix+id)
	}
	sort.Strings(codes)
	return codes
}

func entryCodes(entries []sidebarEntry) []string {
	codes := make([]string, 0, len(entries))
	for _, e := range entries {
		codes = append(codes, e.code)
	}
	sort.Strings(codes)
	return codes
}

// Every sidebar entry in the two Flutter apps has its code in the catalog,
// and the catalog has no code for an entry that is gone. An entry missing
// here is hidden from every role, so a new sidebar page fails this test
// until its row is added to sidebarEntries / supplierSidebarEntries.
func TestSidebarEntriesMatchTheApps(t *testing.T) {
	root := filepath.Join("..", "..", "..")
	t.Run("staff", func(t *testing.T) {
		app := appSidebarCodes(t, filepath.Join(root, "texora360", "lib", "models", "nav_item.dart"), staffNavItemID, "nav_")
		require.Equal(t, app, entryCodes(sidebarEntries),
			"texora360 sidebar entries vs sidebarEntries in sidebar.go")
	})
	t.Run("supplier", func(t *testing.T) {
		app := appSidebarCodes(t, filepath.Join(root, "texora_supplier", "lib", "portal", "supplier_nav_items.dart"), supplierNavItemID, "snav_")
		require.Equal(t, app, entryCodes(supplierSidebarEntries),
			"texora_supplier sidebar entries vs supplierSidebarEntries in sidebar.go")
	})
}
