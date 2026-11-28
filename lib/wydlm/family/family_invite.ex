defmodule Wydlm.Family.FamilyInvite do
  @moduledoc """
  A pending invitation to link two accounts.

  `token` holds the hashed form of the token emailed to `invited_email`.
  """

  use Ecto.Schema
  import Ecto.Changeset

  alias Wydlm.Accounts.User

  schema "family_invites" do
    belongs_to :inviter, User
    field :invited_email, :string
    field :invitee_role, :string
    belongs_to :teen, User
    field :token, :binary

    timestamps(type: :utc_datetime_usec, updated_at: false)
  end

  @doc """
  A changeset validating the invited email address.
  """
  def changeset(invite, attrs) do
    invite
    |> cast(attrs, [:invited_email])
    |> validate_required([:invited_email])
    |> validate_format(:invited_email, ~r/^[^@,;\s]+@[^@,;\s]+$/,
      message: "must have the @ sign and no spaces"
    )
  end
end
