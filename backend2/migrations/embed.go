// Package migrations embeds backend2's SQL migration files into the
// compiled binary, so a deploy is a single self-contained executable with
// no separate migrations directory to ship alongside it.
package migrations

import "embed"

//go:embed *.sql
var FS embed.FS
