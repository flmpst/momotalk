package main

import (
	"database/sql"
	"log"

	_ "modernc.org/sqlite"
)

func initDB() {
	var err error
	db, err = sql.Open("sqlite", "./momotalk.db?_pragma=journal_mode(WAL)&_pragma=foreign_keys(ON)&_pragma=busy_timeout(5000)")
	if err != nil {
		log.Fatal(err)
	}
	db.SetMaxOpenConns(2)
	db.SetMaxIdleConns(2)

	schema := `
	CREATE TABLE IF NOT EXISTS users (
		id TEXT PRIMARY KEY,
		name TEXT UNIQUE NOT NULL,
		password TEXT NOT NULL,
		friend_code TEXT UNIQUE NOT NULL,
		avatar TEXT DEFAULT '',
		bio TEXT DEFAULT '',
		role TEXT DEFAULT 'user',
		banned INTEGER DEFAULT 0,
		banned_until DATETIME,
		last_seen DATETIME,
		created_at DATETIME DEFAULT CURRENT_TIMESTAMP
	);

	CREATE TABLE IF NOT EXISTS contacts (
		id TEXT PRIMARY KEY,
		owner_id TEXT NOT NULL,
		friend_id TEXT NOT NULL,
		created_at DATETIME DEFAULT CURRENT_TIMESTAMP,
		UNIQUE(owner_id, friend_id),
		FOREIGN KEY (owner_id) REFERENCES users(id),
		FOREIGN KEY (friend_id) REFERENCES users(id)
	);

	CREATE TABLE IF NOT EXISTS friend_requests (
		id TEXT PRIMARY KEY,
		from_user_id TEXT NOT NULL,
		to_user_id TEXT NOT NULL,
		status TEXT DEFAULT 'pending',
		created_at DATETIME DEFAULT CURRENT_TIMESTAMP,
		FOREIGN KEY (from_user_id) REFERENCES users(id),
		FOREIGN KEY (to_user_id) REFERENCES users(id)
	);

	CREATE TABLE IF NOT EXISTS follows (
		follower_id TEXT NOT NULL,
		following_id TEXT NOT NULL,
		created_at DATETIME DEFAULT CURRENT_TIMESTAMP,
		PRIMARY KEY(follower_id, following_id),
		FOREIGN KEY (follower_id) REFERENCES users(id),
		FOREIGN KEY (following_id) REFERENCES users(id)
	);

	CREATE TABLE IF NOT EXISTS conversations (
		id TEXT NOT NULL,
		type TEXT NOT NULL,
		user_id TEXT NOT NULL,
		last_msg_content TEXT,
		last_msg_time DATETIME,
		unread_count INTEGER DEFAULT 0,
		muted INTEGER DEFAULT 0,
		pinned INTEGER DEFAULT 0,
		archived INTEGER DEFAULT 0,
		updated_at DATETIME DEFAULT CURRENT_TIMESTAMP,
		PRIMARY KEY(id, user_id),
		FOREIGN KEY (user_id) REFERENCES users(id)
	);

	CREATE TABLE IF NOT EXISTS messages (
		id TEXT PRIMARY KEY,
		conversation_id TEXT NOT NULL,
		sender_id TEXT NOT NULL,
		content TEXT NOT NULL,
		message_type TEXT DEFAULT 'TEXT',
		meta TEXT DEFAULT '{}',
		reply_to_id TEXT,
		edited_at DATETIME,
		deleted_at DATETIME,
		created_at DATETIME DEFAULT CURRENT_TIMESTAMP,
		FOREIGN KEY (sender_id) REFERENCES users(id)
	);

	CREATE TABLE IF NOT EXISTS groups_table (
		id TEXT PRIMARY KEY,
		name TEXT NOT NULL,
		announcement TEXT DEFAULT '',
		avatar TEXT DEFAULT '',
		group_code TEXT UNIQUE NOT NULL,
		created_at DATETIME DEFAULT CURRENT_TIMESTAMP
	);

	CREATE TABLE IF NOT EXISTS group_members (
		group_id TEXT NOT NULL,
		user_id TEXT NOT NULL,
		role TEXT DEFAULT 'MEMBER',
		joined_at DATETIME DEFAULT CURRENT_TIMESTAMP,
		PRIMARY KEY(group_id, user_id),
		FOREIGN KEY (group_id) REFERENCES groups_table(id) ON DELETE CASCADE,
		FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE
	);

	CREATE TABLE IF NOT EXISTS posts (
		id TEXT PRIMARY KEY,
		user_id TEXT NOT NULL,
		content TEXT,
		images TEXT DEFAULT '[]',
		video TEXT DEFAULT '',
		channel TEXT DEFAULT 'PUBLIC',
		reply_to_post_id TEXT,
		likes_count INTEGER DEFAULT 0,
		comments_count INTEGER DEFAULT 0,
		edited_at DATETIME,
		deleted_at DATETIME,
		created_at DATETIME DEFAULT CURRENT_TIMESTAMP,
		FOREIGN KEY (user_id) REFERENCES users(id)
	);

	CREATE TABLE IF NOT EXISTS post_likes (
		user_id TEXT NOT NULL,
		post_id TEXT NOT NULL,
		created_at DATETIME DEFAULT CURRENT_TIMESTAMP,
		PRIMARY KEY(user_id, post_id),
		FOREIGN KEY (user_id) REFERENCES users(id),
		FOREIGN KEY (post_id) REFERENCES posts(id) ON DELETE CASCADE
	);

	CREATE TABLE IF NOT EXISTS post_comments (
		id TEXT PRIMARY KEY,
		post_id TEXT NOT NULL,
		user_id TEXT NOT NULL,
		content TEXT NOT NULL,
		reply_to_comment_id TEXT,
		created_at DATETIME DEFAULT CURRENT_TIMESTAMP,
		FOREIGN KEY (post_id) REFERENCES posts(id) ON DELETE CASCADE,
		FOREIGN KEY (user_id) REFERENCES users(id)
	);

	CREATE TABLE IF NOT EXISTS offline_messages (
		id TEXT PRIMARY KEY,
		receiver_id TEXT NOT NULL,
		payload TEXT NOT NULL,
		created_at DATETIME DEFAULT CURRENT_TIMESTAMP
	);

	CREATE TABLE IF NOT EXISTS file_hashes (
		sha256 TEXT PRIMARY KEY,
		url TEXT NOT NULL,
		name TEXT NOT NULL,
		mime TEXT DEFAULT '',
		size INTEGER DEFAULT 0,
		created_at DATETIME DEFAULT CURRENT_TIMESTAMP
	);

	CREATE INDEX IF NOT EXISTS idx_messages_conversation ON messages(conversation_id, created_at);
	CREATE INDEX IF NOT EXISTS idx_conversations_user ON conversations(user_id, updated_at);
	CREATE INDEX IF NOT EXISTS idx_posts_user ON posts(user_id, created_at DESC);
	CREATE INDEX IF NOT EXISTS idx_posts_channel ON posts(channel, created_at DESC);
	CREATE INDEX IF NOT EXISTS idx_post_comments_post ON post_comments(post_id, created_at);
	CREATE INDEX IF NOT EXISTS idx_follows_follower ON follows(follower_id);
	CREATE INDEX IF NOT EXISTS idx_follows_following ON follows(following_id);
	CREATE INDEX IF NOT EXISTS idx_friend_requests_to ON friend_requests(to_user_id, status);
	CREATE INDEX IF NOT EXISTS idx_offline_receiver ON offline_messages(receiver_id, created_at);
	`

	_, err = db.Exec(schema)
	if err != nil {
		log.Fatal("Database schema error:", err)
	}

	migrations := []struct {
		col string
		sql string
	}{
		{"role", "ALTER TABLE users ADD COLUMN role TEXT DEFAULT 'user'"},
		{"banned", "ALTER TABLE users ADD COLUMN banned INTEGER DEFAULT 0"},
		{"banned_until", "ALTER TABLE users ADD COLUMN banned_until DATETIME"},
		{"token_version", "ALTER TABLE users ADD COLUMN token_version INTEGER DEFAULT 0"},
	}
	// 查询已有列，跳过已存在的迁移
	colRows, err := db.Query("PRAGMA table_info(users)")
	if err == nil {
		existing := map[string]bool{}
		for colRows.Next() {
			var cid int
			var name, colType string
			var notnull int
			var dflt, pk interface{}
			colRows.Scan(&cid, &name, &colType, &notnull, &dflt, &pk)
			existing[name] = true
		}
		colRows.Close()
		for _, m := range migrations {
			if existing[m.col] {
				continue
			}
			if _, err := db.Exec(m.sql); err != nil {
				log.Printf("[DB] migration note: %v", err)
			}
		}
	}

	// 迁移：移除 messages 表无效外键（conversations.id 不是 UNIQUE）
	if _, err := db.Exec(`CREATE TABLE IF NOT EXISTS messages_new (
		id TEXT PRIMARY KEY,
		conversation_id TEXT NOT NULL,
		sender_id TEXT NOT NULL,
		content TEXT NOT NULL,
		message_type TEXT DEFAULT 'TEXT',
		meta TEXT DEFAULT '{}',
		reply_to_id TEXT,
		edited_at DATETIME,
		deleted_at DATETIME,
		created_at DATETIME DEFAULT CURRENT_TIMESTAMP,
		FOREIGN KEY (sender_id) REFERENCES users(id)
	)`); err == nil {
		// 检查旧表是否有无效外键，有则替换
		var fkCount int
		db.QueryRow("SELECT COUNT(*) FROM pragma_foreign_key_list('messages') WHERE \"table\"='conversations'").Scan(&fkCount)
		if fkCount > 0 {
			db.Exec("INSERT OR IGNORE INTO messages_new SELECT * FROM messages")
			db.Exec("DROP TABLE messages")
			db.Exec("ALTER TABLE messages_new RENAME TO messages")
			log.Println("[DB] migrated messages table (removed invalid FK)")
		} else {
			db.Exec("DROP TABLE messages_new")
		}
	}

	log.Println("[DB] database initialized")
}
