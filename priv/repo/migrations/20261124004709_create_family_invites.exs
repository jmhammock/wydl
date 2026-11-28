defmodule Wydlm.Repo.Migrations.CreateFamilyInvites do
  use Ecto.Migration

  def change do
    create table(:family_invites) do
      add :inviter_id, references(:users, on_delete: :delete_all), null: false
      add :invited_email, :string, null: false
      add :invitee_role, :string, null: false
      add :teen_id, references(:users, on_delete: :delete_all)
      add :token, :binary, null: false, size: 32

      timestamps(type: :utc_datetime_usec, updated_at: false)
    end

    create index(:family_invites, [:token])
    create index(:family_invites, [:inviter_id])
  end
end
