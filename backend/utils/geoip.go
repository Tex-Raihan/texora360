package utils

import (
	"encoding/json"
	"net/http"
	"strings"
	"time"
)

type geoIPResponse struct {
	Status     string `json:"status"`
	Country    string `json:"country"`
	RegionName string `json:"regionName"`
	City       string `json:"city"`
}

var geoIPClient = &http.Client{Timeout: 3 * time.Second}

// LookupIPLocation resolves a public IP address to a "City, Country" string
// using a free IP geolocation lookup. It returns "" for private/loopback
// addresses or when the lookup fails, so callers can store an empty
// location instead of failing the request.
func LookupIPLocation(ip string) string {
	ip = strings.TrimSpace(ip)
	if ip == "" || isPrivateOrLoopbackIP(ip) {
		return ""
	}

	resp, err := geoIPClient.Get("http://ip-api.com/json/" + ip + "?fields=status,country,regionName,city")
	if err != nil {
		return ""
	}
	defer resp.Body.Close()

	var data geoIPResponse
	if err := json.NewDecoder(resp.Body).Decode(&data); err != nil || data.Status != "success" {
		return ""
	}

	parts := make([]string, 0, 2)
	if data.City != "" {
		parts = append(parts, data.City)
	}
	if data.Country != "" {
		parts = append(parts, data.Country)
	}
	return strings.Join(parts, ", ")
}

func isPrivateOrLoopbackIP(ip string) bool {
	switch {
	case ip == "127.0.0.1", ip == "::1":
		return true
	case strings.HasPrefix(ip, "10."), strings.HasPrefix(ip, "192.168."):
		return true
	case strings.HasPrefix(ip, "172."):
		// 172.16.0.0 – 172.31.255.255
		parts := strings.Split(ip, ".")
		if len(parts) >= 2 {
			if second := parts[1]; second >= "16" && second <= "31" {
				return true
			}
		}
		return false
	default:
		return false
	}
}
