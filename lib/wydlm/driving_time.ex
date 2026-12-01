defmodule Wydlm.DrivingTime do
  @moduledoc """
  The DrivingTime context: logging and totaling supervised driving sessions.

  A session can only be logged by a parent who is linked to the teen. That
  invariant is enforced here, in one place, rather than scattered across the UI.
  """

  import Ecto.Query, warn: false

  alias Wydlm.Accounts.User
  alias Wydlm.DrivingTime.DriveSession
  alias Wydlm.Family
  alias Wydlm.Repo

  @required_total_hours 50
  @required_night_hours 10

  @in_progress "in_progress"
  @stopped "stopped"
  @finalized "finalized"

  @doc "The required total hours."
  def required_total_hours, do: @required_total_hours

  @doc "The required night hours."
  def required_night_hours, do: @required_night_hours

  @doc "The required total in minutes."
  def required_total_minutes, do: @required_total_hours * 60

  @doc "The required night hours in minutes."
  def required_night_minutes, do: @required_night_hours * 60

  ## Manual logging

  @doc "Logs a completed session directly."
  def create_manual_session(%User{} = parent, %User{} = teen, attrs) do
    with :ok <- assert_parent(parent),
         :ok <- assert_linked(parent, teen) do
      %DriveSession{parent_id: parent.id, teen_id: teen.id, status: @finalized}
      |> DriveSession.manual_changeset(attrs)
      |> Repo.insert()
    end
  end

  ## Timer lifecycle

  @doc "Starts a timer for the given linked teen."
  def start_timer(%User{} = parent, %User{} = teen, kind) do
    with :ok <- assert_parent(parent),
         :ok <- assert_linked(parent, teen),
         :ok <- assert_no_pending_session(parent) do
      %DriveSession{
        parent_id: parent.id,
        teen_id: teen.id,
        status: @in_progress,
        started_at: DateTime.utc_now(),
        kind: kind
      }
      |> Repo.insert()
    end
  end

  @doc "Stops a running timer, recording its end time."
  def stop_timer(%DriveSession{} = session) do
    session
    |> Ecto.Changeset.change(status: @stopped, ended_at: DateTime.utc_now())
    |> Repo.update()
  end

  @doc "Finalizes a stopped timer, computing its date and duration."
  def finalize(%DriveSession{} = session, notes) do
    session
    |> Ecto.Changeset.change(
      status: @finalized,
      notes: notes,
      duration_minutes: elapsed_minutes(session.started_at, session.ended_at),
      date: DateTime.to_date(session.ended_at)
    )
    |> Repo.update()
  end

  @doc "Discards a not-yet-finalized timer session."
  def discard(%DriveSession{status: status} = session) when status in [@in_progress, @stopped] do
    Repo.delete(session)
  end

  def discard(%DriveSession{}), do: {:error, :already_finalized}

  @doc "The pending (recording or stopped) session for a parent, if any."
  def active_timer(%User{} = parent) do
    from(s in DriveSession,
      where: s.parent_id == ^parent.id and s.status in [@in_progress, @stopped],
      preload: [:teen],
      order_by: [desc: s.id],
      limit: 1
    )
    |> Repo.one()
  end

  ## Reading

  @doc "The finalized sessions for a teen, newest first."
  def list_sessions(%User{} = teen) do
    from(s in DriveSession,
      where: s.teen_id == ^teen.id and s.status == @finalized,
      order_by: [desc: s.date, desc: s.id]
    )
    |> Repo.all()
  end

  @doc "Total and night minutes for a teen's finalized sessions."
  def totals(%User{} = teen) do
    rows =
      from(s in DriveSession,
        where: s.teen_id == ^teen.id and s.status == @finalized,
        select: {s.duration_minutes, s.kind}
      )
      |> Repo.all()

    total = Enum.reduce(rows, 0, fn {minutes, _kind}, acc -> acc + (minutes || 0) end)

    night =
      Enum.reduce(rows, 0, fn {minutes, kind}, acc ->
        if kind == "night", do: acc + (minutes || 0), else: acc
      end)

    %{total_minutes: total, night_minutes: night}
  end

  ## Guards

  defp assert_parent(%User{} = parent) do
    if User.parent?(parent), do: :ok, else: {:error, :not_a_parent}
  end

  defp assert_linked(parent, teen) do
    if Family.linked?(parent.id, teen.id), do: :ok, else: {:error, :not_linked}
  end

  defp assert_no_pending_session(parent) do
    if active_timer(parent), do: {:error, :timer_already_running}, else: :ok
  end

  defp elapsed_minutes(started_at, ended_at) do
    seconds = DateTime.diff(ended_at, started_at, :second)
    max(1, round(seconds / 60))
  end
end
