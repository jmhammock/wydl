defmodule Wydlm.Repo.Migrations.CreateDriveSessions do
  use Ecto.Migration

  def change do
    create table(:drive_sessions) do
      add :teen_id, references(:users, on_delete: :delete_all), null: false
      add :parent_id, references(:users, on_delete: :delete_all), null: false
      add :status, :string, null: false, default: "finalized"
      add :started_at, :utc_datetime_usec
      add :ended_at, :utc_datetime_usec
      add :date, :date
      add :duration_minutes, :integer
      add :kind, :string, null: false, default: "day"
      add :notes, :text

      timestamps(type: :utc_datetime_usec)
    end

    create index(:drive_sessions, [:teen_id])
    create index(:drive_sessions, [:parent_id])
  end
end
