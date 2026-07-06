package main

import (
	"database/sql"
	"time"
)

const (
	maxUploadSize    = 32 << 20
	revokeTimeLimit  = 30 * time.Minute
	defaultPageLimit = 30
	maxSearchLimit   = 50
)

var (
	db         *sql.DB
	jwtSecret  []byte
	corsOrigin = "*"
	bcryptCost = 12
	adminKey   string
)
