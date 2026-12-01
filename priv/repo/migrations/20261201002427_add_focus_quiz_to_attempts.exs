defmodule Wydlm.Repo.Migrations.AddFocusQuizToAttempts do
  use Ecto.Migration

  @disable_ddl_transaction true

  # SQLite cannot drop NOT NULL via ALTER, so the table is rebuilt. This mirrors
  # the pattern in the earlier taxonomy-hardening migration.
  def up do
    repo().checkout(fn ->
      sql!("PRAGMA foreign_keys = OFF")

      try do
        sql!("""
        CREATE TABLE attempts_new (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          visitor_id TEXT,
          bank_id INTEGER NOT NULL CONSTRAINT attempts_bank_id_fkey REFERENCES banks(id) ON DELETE CASCADE,
          user_id INTEGER CONSTRAINT attempts_user_id_fkey REFERENCES users(id) ON DELETE SET NULL,
          drive_session_id INTEGER CONSTRAINT attempts_drive_session_id_fkey REFERENCES drive_sessions(id) ON DELETE SET NULL,
          mode TEXT NOT NULL,
          status TEXT NOT NULL DEFAULT 'in_progress',
          question_count INTEGER NOT NULL,
          correct_count INTEGER NOT NULL DEFAULT 0,
          started_at TEXT,
          finished_at TEXT,
          inserted_at TEXT NOT NULL,
          updated_at TEXT NOT NULL
        )
        """)

        sql!("""
        INSERT INTO attempts_new
          (id, visitor_id, bank_id, user_id, drive_session_id, mode, status, question_count, correct_count, started_at, finished_at, inserted_at, updated_at)
        SELECT id, visitor_id, bank_id, NULL, NULL, mode, status, question_count, correct_count, started_at, finished_at, inserted_at, updated_at
        FROM attempts
        """)

        sql!("DROP TABLE attempts")
        sql!("ALTER TABLE attempts_new RENAME TO attempts")

        sql!(
          "CREATE INDEX attempts_visitor_id_inserted_at_index ON attempts (visitor_id, inserted_at)"
        )

        sql!(
          "CREATE INDEX attempts_user_id_mode_status_index ON attempts (user_id, mode, status)"
        )

        sql!(
          "CREATE UNIQUE INDEX attempts_one_focus_quiz_per_teen_index ON attempts (user_id) WHERE mode = 'focus' AND status = 'assigned'"
        )
      after
        sql!("PRAGMA foreign_keys = ON")
      end
    end)
  end

  def down do
    raise "Irreversible: visitor_id was made nullable and focus-quiz columns were added"
  end

  defp sql!(statement), do: repo().query!(statement)
end
