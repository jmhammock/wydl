defmodule Wydlm.Family.FamilyLink do
  @moduledoc """
  A link between a parent account and a teen account.

  A row existing means the parent is authorized to log driving time for the
  teen. There is no status column: unlinking deletes the row.
  """

  use Ecto.Schema

  alias Wydlm.Accounts.User

  schema "family_links" do
    belongs_to :parent, User
    belongs_to :teen, User

    timestamps(type: :utc_datetime_usec)
  end
end
