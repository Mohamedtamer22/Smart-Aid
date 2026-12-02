-- Speeds up unread-count and unread-list queries. Safe to run on existing data.
CREATE INDEX IF NOT EXISTS idx_notifications_unread
  ON notifications (user_id, created_at DESC)
  WHERE read_at IS NULL;
