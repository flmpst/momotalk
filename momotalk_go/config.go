package main

import (
	"database/sql"
)

const (
	maxUploadSize     = 32 << 20
	maxJSONBodySize   = 1 << 20
	maxNameLen        = 32
	maxBioLen         = 200
	maxContentLen     = 5000
	maxMessageLen     = 5000
	maxAnnounceLen    = 1000
	maxCommentLen     = 2000
)

var (
	db         *sql.DB
	jwtSecret  []byte
	corsOrigin = ""
	bcryptCost = 12
)
