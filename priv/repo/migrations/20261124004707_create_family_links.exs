defmodule Wydlm.Repo.Migrations.CreateFamilyLinks do
  use Ecto.Migration

  def change do
    create table(:family_links) do
      add :parent_id, references(:users, on_delete: :delete_all), null: false
      add :teen_id, references(:users, on_delete: :delete_all), null: false

      timestamps(type: :utc_datetime_usec)
    end

    create unique_index(:family_links, [:parent_id, :teen_id])
    create index(:family_links, [:teen_id])
  end
end
