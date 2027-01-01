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
	"image/webp": ".webp",
	"video/mp4":  ".mp4", "video/quicktime": ".mov", "video/webm": ".webm",
	"audio/mpeg": ".mp3", "audio/ogg": ".ogg", "audio/wav": ".wav",
	"application/pdf": ".pdf", "application/zip": ".zip",
}

var safeUploadExts = map[string]bool{
	".jpg": true, ".jpeg": true, ".png": true, ".gif": true, ".webp": true,
	".mp4": true, ".mov": true, ".webm": true,
	".mp3": true, ".ogg": true, ".wav": true, ".flac": true, ".m4a": true,
	".pdf": true, ".zip": true, ".tar": true, ".gz": true, ".7z": true,
	".txt": true, ".md": true, ".csv": true, ".json": true,
	".doc": true, ".docx": true, ".xls": true, ".xlsx": true, ".ppt": true, ".pptx": true,
}

func mimeToExt(mime string) string {
	base := strings.ToLower(strings.TrimSpace(strings.Split(mime, ";")[0]))
	return mimeExtMap[base]
}

func safeStorageExt(safeName, detectedMIME string) string {
	ext := strings.ToLower(filepath.Ext(safeName))
	if ext == "" {
		ext = mimeToExt(detectedMIME)
	}
	if safeUploadExts[ext] {
		return ext
	}
	return ".bin"
}

func sanitizeFilename(name string) string {
	// 1. Strip directory components (handle both POSIX and Windows separators)
	s := strings.ReplaceAll(name, "\\", "/")
	s = filepath.Base(s)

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
	r.Body = http.MaxBytesReader(w, r.Body, maxUploadSize+(1<<20))
	if err := r.ParseMultipartForm(maxUploadSize); err != nil {
		jsonError(w, 400, "INVALID_UPLOAD", "failed to parse upload form")
		return
	}
	file, handler, err := r.FormFile("file")
	if err != nil {
		jsonError(w, 400, "NO_FILE", "no file selected")
		return
	}
	defer file.Close()

	data, err := io.ReadAll(io.LimitReader(file, int64(maxUploadSize)+1))
	if err != nil {
		jsonError(w, 500, "INTERNAL_ERROR", "failed to read file")
		return
	}
	if len(data) > maxUploadSize {
		jsonError(w, 413, "FILE_TOO_LARGE", "file exceeds 32MB limit")
		return
	}

	hash := sha256.Sum256(data)
	sha256hash := hex.EncodeToString(hash[:])

	detectedMIME := http.DetectContentType(data)
	mimeType := detectedMIME
	headerMIME := strings.ToLower(strings.TrimSpace(strings.Split(handler.Header.Get("Content-Type"), ";")[0]))
	if strings.HasPrefix(detectedMIME, "application/octet-stream") && headerMIME != "" &&
		headerMIME != "text/html" && headerMIME != "image/svg+xml" && headerMIME != "application/javascript" {
		mimeType = headerMIME
	}

	// Sanitize filename against path traversal, control chars, etc.
	safeName := sanitizeFilename(handler.Filename)
	ext := safeStorageExt(safeName, mimeType)
	filename := sha256hash + ext
	url := "/uploads/" + filename

	// Check if a file with this hash already exists
	var existingURL string
	err = db.QueryRow("SELECT url FROM file_hashes WHERE sha256 = ?", sha256hash).Scan(&existingURL)
	if err == nil {
		log.Printf("[Upload] dedup: name=%s sha256=%s url=%s", safeName, sha256hash, existingURL)
		jsonResponse(w, 200, UploadResult{
			URL: existingURL, Name: safeName,
			MIME: mimeType,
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

	log.Printf("[Upload] file: name=%s size=%d mime=%s sha256=%s", safeName, len(data), mimeType, sha256hash)

	_, err = db.Exec("INSERT INTO file_hashes (sha256, url, name, mime, size) VALUES (?, ?, ?, ?, ?)",
		sha256hash, url, safeName, mimeType, int64(len(data)))
	if err != nil {
		log.Printf("[Upload] failed to record file hash: %v", err)
	}

	jsonResponse(w, 200, UploadResult{
		URL: url, Name: safeName,
		MIME: mimeType,
		Size: int64(len(data)), SHA256: sha256hash,
	})
}
