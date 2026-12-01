defmodule Wydlm.DrivingTime.DriveSession do
  @moduledoc """
  A single driving-time session for a teen, logged by a linked parent.

  A session is either logged manually (finalized immediately) or recorded with
  a start/stop timer. Timer sessions move through three statuses:

    * `in_progress` — recording, `started_at` set
    * `stopped` — stop pressed, `ended_at` set, awaiting finalization
    * `finalized` — done, `date` and `duration_minutes` computed
  """

  use Ecto.Schema
  import Ecto.Changeset

  alias Wydlm.Accounts.User

  @kinds ~w(day night)

  schema "drive_sessions" do
    belongs_to :teen, User
    belongs_to :parent, User

    field :status, :string, default: "finalized"
    field :started_at, :utc_datetime_usec
    field :ended_at, :utc_datetime_usec
    field :date, :date
    field :duration_minutes, :integer
    field :kind, :string, default: "day"
    field :notes, :string

    timestamps(type: :utc_datetime_usec)
  end

  @doc """
  A changeset for a manually-logged (already finalized) session.
  """
  def manual_changeset(session, attrs) do
    session
    |> cast(attrs, [:date, :duration_minutes, :kind, :notes])
    |> validate_required([:date, :duration_minutes])
    |> validate_inclusion(:kind, @kinds)
    |> validate_number(:duration_minutes, greater_than: 0)
    |> validate_not_in_future(:date)
  end

  defp validate_not_in_future(changeset, field) do
    validate_change(changeset, field, fn field, date ->
      if Date.compare(date, local_today()) == :gt do
        [{field, "can't be in the future"}]
      else
        []
      end
    end)
  end

  defp local_today do
    NaiveDateTime.local_now() |> NaiveDateTime.to_date()
  end
end
