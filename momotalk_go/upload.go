package main

import (
	"crypto/sha256"
	"encoding/hex"
	"io"
	"log"
	"net/http"
	"os"
	"path/filepath"
	"strings"
	"unicode"
)

var mimeExtMap = map[string]string{
	"image/jpeg": ".jpg", "image/png": ".png", "image/gif": ".gif",
	"image/webp": ".webp", "image/svg+xml": ".svg",
	"video/mp4": ".mp4", "video/quicktime": ".mov", "video/webm": ".webm",
	"audio/mpeg": ".mp3", "audio/ogg": ".ogg", "audio/wav": ".wav",
	"application/pdf": ".pdf", "application/zip": ".zip",
}

func mimeToExt(mime string) string {
	return mimeExtMap[mime]
}

func sanitizeFilename(name string) string {
	// 1. Strip directory components
	s := filepath.Base(name)

	// 2. Strip leading/trailing whitespace and dots
	s = strings.TrimFunc(s, func(r rune) bool {
		return unicode.IsSpace(r) || r == '.'
	})

	// 3. Remove control characters (0x00-0x1F)
	s = strings.Map(func(r rune) rune {
		if r < 0x20 {
			return -1
		}
		return r
	}, s)

	// 4. Limit length to 255 bytes
	if len(s) > 255 {
		s = s[:255]
		// Re-trim in case truncation created trailing dot/space
		s = strings.TrimRightFunc(s, func(r rune) bool {
			return unicode.IsSpace(r) || r == '.'
		})
	}

	// 5. Handle Windows reserved names (CON, NUL, AUX, COM1-9, LPT1-9, PRN)
	reserved := map[string]bool{
		"con": true, "nul": true, "aux": true, "prn": true,
		"com1": true, "com2": true, "com3": true, "com4": true,
		"com5": true, "com6": true, "com7": true, "com8": true, "com9": true,
		"lpt1": true, "lpt2": true, "lpt3": true, "lpt4": true,
		"lpt5": true, "lpt6": true, "lpt7": true, "lpt8": true, "lpt9": true,
	}
	base := strings.ToLower(strings.TrimSuffix(s, filepath.Ext(s)))
	if reserved[base] {
		s = "_" + s
	}

	// 6. Default fallback
	if s == "" {
		s = "unnamed_file"
	}

	return s
}

func handleUpload(w http.ResponseWriter, r *http.Request) {
	r.Body = http.MaxBytesReader(w, r.Body, 32<<20)
	if err := r.ParseMultipartForm(32 << 20); err != nil {
		jsonError(w, 400, "INVALID_UPLOAD", "failed to parse upload form")
		return
	}
	file, handler, err := r.FormFile("file")
	if err != nil {
		jsonError(w, 400, "NO_FILE", "no file selected")
		return
	}
	defer file.Close()

	data, err := io.ReadAll(io.LimitReader(file, int64(maxUploadSize)))
	if err != nil {
		jsonError(w, 500, "INTERNAL_ERROR", "failed to read file")
		return
	}

	hash := sha256.Sum256(data)
	sha256hash := hex.EncodeToString(hash[:])
	mime := handler.Header.Get("Content-Type")
	if mime == "" || mime == "application/octet-stream" {
		mime = http.DetectContentType(data)
	}

	// Sanitize filename against path traversal, control chars, etc.
	safeName := sanitizeFilename(handler.Filename)
	ext := filepath.Ext(safeName)
	if ext == "" {
		ext = mimeToExt(mime)
	}
	filename := sha256hash + ext
	url := "/uploads/" + filename

	// Check if a file with this hash already exists
	var existingURL string
	err = db.QueryRow("SELECT url FROM file_hashes WHERE sha256 = ?", sha256hash).Scan(&existingURL)
	if err == nil {
		log.Printf("[Upload] dedup: name=%s sha256=%s url=%s", safeName, sha256hash, existingURL)
		jsonResponse(w, 200, UploadResult{
			URL: existingURL, Name: safeName,
			MIME: mime,
			Size: int64(len(data)), SHA256: sha256hash,
		})
		return
	}

	if err := os.MkdirAll("uploads", 0755); err != nil {
		jsonError(w, 500, "INTERNAL_ERROR", "failed to create upload directory")
		return
	}
	savePath := filepath.Join("uploads", filename)
	if _, err := os.Stat(savePath); os.IsNotExist(err) {
		if err := os.WriteFile(savePath, data, 0644); err != nil {
			jsonError(w, 500, "INTERNAL_ERROR", "failed to save file")
			return
		}
	}

	log.Printf("[Upload] file: name=%s size=%d mime=%s sha256=%s", safeName, len(data), mime, sha256hash)

	_, err = db.Exec("INSERT INTO file_hashes (sha256, url, name, mime, size) VALUES (?, ?, ?, ?, ?)",
		sha256hash, url, safeName, mime, int64(len(data)))
	if err != nil {
		log.Printf("[Upload] failed to record file hash: %v", err)
	}

	jsonResponse(w, 200, UploadResult{
		URL: url, Name: safeName,
		MIME: mime,
		Size: int64(len(data)), SHA256: sha256hash,
	})
}
