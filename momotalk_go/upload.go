package main

import (
	"crypto/sha256"
	"encoding/hex"
	"io"
	"log"
	"net/http"
	"os"
	"path/filepath"
)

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

	// Sanitize: strip directory components, keep safe base name only
	safeName := filepath.Base(handler.Filename)
	ext := filepath.Ext(safeName)
	filename := sha256hash + ext
	url := "/uploads/" + filename

	// Check if a file with this hash already exists
	var existingURL string
	err = db.QueryRow("SELECT url FROM file_hashes WHERE sha256 = ?", sha256hash).Scan(&existingURL)
	if err == nil {
		log.Printf("[Upload] dedup: name=%s sha256=%s url=%s", safeName, sha256hash, existingURL)
		jsonResponse(w, 200, UploadResult{
			URL: existingURL, Name: safeName,
			MIME: handler.Header.Get("Content-Type"),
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

	log.Printf("[Upload] file: name=%s size=%d mime=%s sha256=%s", safeName, len(data), handler.Header.Get("Content-Type"), sha256hash)

	_, err = db.Exec("INSERT INTO file_hashes (sha256, url, name, mime, size) VALUES (?, ?, ?, ?, ?)",
		sha256hash, url, safeName, handler.Header.Get("Content-Type"), int64(len(data)))
	if err != nil {
		log.Printf("[Upload] failed to record file hash: %v", err)
	}

	jsonResponse(w, 200, UploadResult{
		URL: url, Name: safeName,
		MIME: handler.Header.Get("Content-Type"),
		Size: int64(len(data)), SHA256: sha256hash,
	})
}
