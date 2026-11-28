defmodule WydlmWeb.DrivingTimeComponents do
  @moduledoc """
  Shared driving-time UI: progress summary and the session log.
  """

  use WydlmWeb, :html

  alias Wydlm.Accounts.User
  alias Wydlm.DrivingTime

  attr :totals, :map, required: true

  def progress(assigns) do
    ~H"""
    <section class="card card-border bg-base-100">
      <div class="card-body">
        <h2 class="card-title text-base">Progress</h2>

        <div>
          <div class="mb-1 flex items-center justify-between text-sm">
            <span>Total hours</span>
            <span class="font-semibold">
              {hours(@totals.total_minutes)} / {DrivingTime.required_total_hours()}
            </span>
          </div>
          <progress
            class="progress progress-primary w-full"
            value={@totals.total_minutes}
            max={DrivingTime.required_total_minutes()}
          ></progress>
        </div>

        <div>
          <div class="mb-1 flex items-center justify-between text-sm">
            <span>Night hours</span>
            <span class="font-semibold">
              {hours(@totals.night_minutes)} / {DrivingTime.required_night_hours()}
            </span>
          </div>
          <progress
            class="progress progress-accent w-full"
            value={@totals.night_minutes}
            max={DrivingTime.required_night_minutes()}
          ></progress>
        </div>

        <div :if={goal_met?(@totals)} class="alert alert-success">
          <.icon name="hero-check-circle" class="size-5 shrink-0" />
          <span>Requirement met.</span>
        </div>
      </div>
    </section>
    """
  end

  attr :sessions, :list, required: true

  def sessions(assigns) do
    ~H"""
    <section>
      <h2 class="mb-2 text-sm font-semibold uppercase tracking-wider text-neutral">Sessions</h2>

      <div :if={@sessions == []} class="card card-border bg-base-100">
        <div class="card-body py-4 text-sm text-neutral">No sessions logged yet.</div>
      </div>

      <div :if={@sessions != []} class="space-y-2">
        <div :for={session <- @sessions} class="card card-border bg-base-100">
          <div class="card-body py-3">
            <div class="flex items-center justify-between gap-3 text-sm">
              <span class="font-medium">{session.date}</span>
              <span class="badge badge-soft capitalize">{session.kind}</span>
            </div>
            <p class="text-sm text-neutral">{format_minutes(session.duration_minutes)}</p>
            <p :if={session.notes} class="text-sm text-neutral">{session.notes}</p>
          </div>
        </div>
      </div>
    </section>
    """
  end

  @doc "The button classes used to render a teen picker."
  def teen_button_class(selected, %User{} = teen) do
    [
      "rounded-lg border px-3 py-2 text-sm transition-colors",
      if(selected && selected.id == teen.id,
        do: "border-primary bg-primary font-semibold text-primary-content",
        else: "border-base-300 bg-base-100 text-base-content"
      )
    ]
  end

  def hours(minutes) do
    value = Float.round(minutes / 60, 1)
    if value == trunc(value), do: trunc(value), else: value
  end

  def format_minutes(nil), do: ""
  def format_minutes(minutes) when minutes < 60, do: "#{minutes}m"

  def format_minutes(minutes) do
    if rem(minutes, 60) == 0 do
      "#{div(minutes, 60)}h"
    else
      "#{div(minutes, 60)}h #{rem(minutes, 60)}m"
    end
  end

  def goal_met?(totals) do
    totals.total_minutes >= DrivingTime.required_total_minutes() and
      totals.night_minutes >= DrivingTime.required_night_minutes()
  end
end
