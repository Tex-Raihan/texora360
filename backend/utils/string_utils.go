package utils

import (
	"regexp"
	"strings"
)


var matchFirstCap = regexp.MustCompile("(.)([A-Z][a-z]+)")
var matchAllCap = regexp.MustCompile("([a-z0-9])([A-Z])")

func CamelToSnake(str string) string {
	snake := matchFirstCap.ReplaceAllString(str, "${1}_${2}")
	snake = matchAllCap.ReplaceAllString(snake, "${1}_${2}")
	return strings.ToLower(snake)
}


// func toCamelCase(input string) string {
// 	parts := strings.Split(input, "_")
// 	for i, p := range parts {
// 		parts[i] = strings.Title(p)
// 	}
// 	return strings.Join(parts, "")
// }
