package main

import (
	"database/sql"
	"net/http"
	"net/http/httptest"
	"os"
	"path/filepath"
	"strings"
	"testing"
	"time"

	"github.com/golang-jwt/jwt/v5"
	_ "modernc.org/sqlite"
)

func setupTestDB(t *testing.T) func() {
	t.Helper()
	prevDB := db
	prevSecret := jwtSecret

	testDB, err := sql.Open("sqlite", ":memory:")
	if err != nil {
		t.Fatalf("open sqlite: %v", err)
	}
	_, err = testDB.Exec(`CREATE TABLE users (
		id TEXT PRIMARY KEY,
		name TEXT UNIQUE NOT NULL,
		password TEXT NOT NULL,
		friend_code TEXT UNIQUE NOT NULL,
		token_version INTEGER DEFAULT 0
	)`)
	if err != nil {
		t.Fatalf("create users table: %v", err)
	}
	db = testDB
	jwtSecret = []byte("test-secret-key-at-least-32-bytes-long")

	return func() {
		testDB.Close()
		db = prevDB
		jwtSecret = prevSecret
	}
}

func TestParseAndVerifyTokenRevocationFromZero(t *testing.T) {
	cleanup := setupTestDB(t)
	defer cleanup()

	_, err := db.Exec("INSERT INTO users (id, name, password, friend_code, token_version) VALUES ('u1', 'alice', 'hash', 'CODE01', 0)")
	if err != nil {
		t.Fatalf("insert user: %v", err)
	}

	makeToken := func(version int) string {
		tok := jwt.NewWithClaims(jwt.SigningMethodHS256, jwt.MapClaims{
			"userId":       "u1",
			"tokenVersion": version,
			"exp":          time.Now().Add(time.Hour).Unix(),
		})
		s, signErr := tok.SignedString(jwtSecret)
		if signErr != nil {
			t.Fatalf("sign token: %v", signErr)
		}
		return s
	}

	// Token issued with tokenVersion=0 must be accepted when DB token_version=0.
	tok0 := makeToken(0)
	uid, code, msg := parseAndVerifyToken(tok0)
	if code != "" || uid != "u1" {
		t.Fatalf("expected valid token for version 0, got uid=%q code=%q msg=%q", uid, code, msg)
	}

	// Revoke user tokens by incrementing token_version from 0 -> 1.
	if _, err := db.Exec("UPDATE users SET token_version = 1 WHERE id = 'u1'"); err != nil {
		t.Fatalf("update token_version: %v", err)
	}

	// Original version-0 token must now be rejected as TOKEN_REVOKED.
	_, code, _ = parseAndVerifyToken(tok0)
	if code != "TOKEN_REVOKED" {
		t.Fatalf("expected TOKEN_REVOKED for version 0 after increment, got %q", code)
	}

	// New version-1 token must succeed.
	tok1 := makeToken(1)
	uid, code, msg = parseAndVerifyToken(tok1)
	if code != "" || uid != "u1" {
		t.Fatalf("expected valid token for version 1, got uid=%q code=%q msg=%q", uid, code, msg)
	}
}

func TestParseAndVerifyTokenRejectsMissingVersion(t *testing.T) {
	cleanup := setupTestDB(t)
	defer cleanup()

	_, _ = db.Exec("INSERT INTO users (id, name, password, friend_code, token_version) VALUES ('u1', 'alice', 'hash', 'CODE01', 0)")
	tok := jwt.NewWithClaims(jwt.SigningMethodHS256, jwt.MapClaims{
		"userId": "u1",
		"exp":    time.Now().Add(time.Hour).Unix(),
	})
	s, _ := tok.SignedString(jwtSecret)
	if _, code, _ := parseAndVerifyToken(s); code != "INVALID_TOKEN" {
		t.Fatalf("expected INVALID_TOKEN when tokenVersion is omitted, got %q", code)
	}
}

func TestSafeStorageExtAndSanitizeFilename(t *testing.T) {
	if got := safeStorageExt("evil.html", "text/html"); got != ".bin" {
		t.Fatalf("expected .html to become .bin, got %q", got)
	}
	if got := safeStorageExt("vector.svg", "image/svg+xml"); got != ".bin" {
		t.Fatalf("expected .svg to become .bin, got %q", got)
	}
	if got := safeStorageExt("photo.PNG", "image/png"); got != ".png" {
		t.Fatalf("expected .PNG to normalize to .png, got %q", got)
	}
	if got := sanitizeFilename(`..\..\evil.txt`); got != "evil.txt" {
		t.Fatalf("expected Windows path traversal to be stripped, got %q", got)
	}
	if got := sanitizeFilename("CON.txt"); got != "_CON.txt" {
		t.Fatalf("expected Windows reserved name prefix, got %q", got)
	}
}

func TestServeUploadsHardening(t *testing.T) {
	dir := t.TempDir()
	if err := os.WriteFile(filepath.Join(dir, "sample.bin"), []byte("<script>alert(1)</script>"), 0644); err != nil {
		t.Fatalf("write sample.bin: %v", err)
	}
	if err := os.WriteFile(filepath.Join(dir, "pic.png"), []byte{0x89, 'P', 'N', 'G', '\r', '\n', 0x1a, '\n'}, 0644); err != nil {
		t.Fatalf("write pic.png: %v", err)
	}

	handler := serveUploads(dir)

	// Directory listing must be 404.
	req := httptest.NewRequest(http.MethodGet, "/", nil)
	rec := httptest.NewRecorder()
	handler.ServeHTTP(rec, req)
	if rec.Code != http.StatusNotFound {
		t.Fatalf("expected 404 for directory listing, got %d", rec.Code)
	}

	// Non-media file must set nosniff, CSP sandbox, and attachment disposition.
	req = httptest.NewRequest(http.MethodGet, "/sample.bin", nil)
	rec = httptest.NewRecorder()
	handler.ServeHTTP(rec, req)
	if rec.Code != http.StatusOK {
		t.Fatalf("expected 200 for sample.bin, got %d", rec.Code)
	}
	if rec.Header().Get("X-Content-Type-Options") != "nosniff" {
		t.Fatalf("missing nosniff header")
	}
	if !strings.Contains(rec.Header().Get("Content-Security-Policy"), "sandbox") {
		t.Fatalf("missing sandbox CSP header")
	}
	if !strings.HasPrefix(rec.Header().Get("Content-Disposition"), "attachment;") {
		t.Fatalf("expected attachment Content-Disposition, got %q", rec.Header().Get("Content-Disposition"))
	}

	// Safe image must serve inline (no attachment disposition) with nosniff.
	req = httptest.NewRequest(http.MethodGet, "/pic.png", nil)
	rec = httptest.NewRecorder()
	handler.ServeHTTP(rec, req)
	if rec.Code != http.StatusOK {
		t.Fatalf("expected 200 for pic.png, got %d", rec.Code)
	}
	if rec.Header().Get("Content-Disposition") != "" {
		t.Fatalf("expected inline image without Content-Disposition, got %q", rec.Header().Get("Content-Disposition"))
	}
}
