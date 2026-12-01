defmodule WydlmWeb.DrivingTimeLive do
  use WydlmWeb, :live_view

  import WydlmWeb.DrivingTimeComponents, only: [teen_button_class: 2, format_minutes: 1]

  alias Wydlm.Accounts.User
  alias Wydlm.DrivingTime
  alias Wydlm.DrivingTime.DriveSession
  alias Wydlm.Family
  alias Wydlm.FocusQuiz

  @impl true
  def mount(_params, _session, socket) do
    user = socket.assigns.current_scope.user

    if User.teen?(user) do
      # Teens don't log sessions; their driving log is the relevant page.
      {:ok, redirect(socket, to: ~p"/drive/log")}
    else
      active = DrivingTime.active_timer(user)
      teens = Family.list_teens(user)

      socket =
        socket
        |> assign(:user, user)
        |> assign(:teens, teens)
        |> assign(:selected_teen, default_teen(teens))
        |> assign(:active_session, active)
        |> assign(:timer_state, timer_state(active))
        |> assign(:manual_form, new_manual_form())
        |> assign(:manual_modal_open, false)
        |> assign(:create_another, false)

      {:ok, socket}
    end
  end

  @impl true
  def handle_event("select_teen", %{"teen-id" => id}, socket) do
    teen = Enum.find(socket.assigns.teens, &(to_string(&1.id) == id))

    socket =
      if teen do
        socket
        |> assign(:selected_teen, teen)
        |> assign(:manual_form, new_manual_form())
      else
        socket
      end

    {:noreply, socket}
  end

  def handle_event("log_manual", params, socket) do
    create_another? = params["create_another"] == "true"
    session_params = params["session"]

    case socket.assigns.selected_teen do
      nil ->
        {:noreply, put_flash(socket, :error, "Select a teen first.")}

      teen ->
        case DrivingTime.create_manual_session(socket.assigns.user, teen, session_params) do
          {:ok, _session} ->
            {:noreply,
             socket
             |> put_flash(:info, "Session logged.")
             |> assign(:manual_form, new_manual_form())
             |> assign(:create_another, create_another?)
             |> assign(:manual_modal_open, create_another?)}

          {:error, %Ecto.Changeset{} = changeset} ->
            {:noreply,
             socket
             |> assign(:manual_form, to_form(changeset, as: :session))
             |> assign(:create_another, create_another?)}

          {:error, _} ->
            {:noreply, put_flash(socket, :error, "You must be linked to this teen to log time.")}
        end
    end
  end

  def handle_event("validate_manual", params, socket) do
    changeset =
      %DriveSession{}
      |> DriveSession.manual_changeset(params["session"] || %{})

    {:noreply,
     socket
     |> assign(:manual_form, to_form(changeset, as: :session))
     |> assign(:create_another, params["create_another"] == "true")}
  end

  def handle_event("open_manual", _params, socket) do
    {:noreply,
     socket
     |> assign(:manual_form, new_manual_form())
     |> assign(:create_another, false)
     |> assign(:manual_modal_open, true)}
  end

  def handle_event("close_manual", _params, socket) do
    {:noreply, assign(socket, :manual_modal_open, false)}
  end

  def handle_event("start_timer", %{"kind" => kind}, socket) do
    case socket.assigns.selected_teen do
      nil ->
        {:noreply, put_flash(socket, :error, "Select a teen first.")}

      teen ->
        case DrivingTime.start_timer(socket.assigns.user, teen, kind) do
          {:ok, _session} ->
            {:noreply,
             socket
             |> assign(:active_session, DrivingTime.active_timer(socket.assigns.user))
             |> assign(:timer_state, :recording)}

          {:error, :timer_already_running} ->
            {:noreply, put_flash(socket, :error, "A timer is already running.")}

          {:error, _} ->
            {:noreply, put_flash(socket, :error, "Couldn't start the timer.")}
        end
    end
  end

  def handle_event("stop_timer", _params, socket) do
    case socket.assigns.active_session do
      nil ->
        {:noreply, socket}

      session ->
        {:ok, updated} = DrivingTime.stop_timer(session)

        {:noreply,
         socket |> assign(:active_session, updated) |> assign(:timer_state, :confirming)}
    end
  end

  def handle_event("finalize_timer", _params, socket) do
    {:noreply, assign(socket, :timer_state, :notes)}
  end

  def handle_event("cancel_finalize", _params, socket) do
    {:noreply, assign(socket, :timer_state, :confirming)}
  end

  def handle_event("save_notes", %{"notes" => notes}, socket) do
    case socket.assigns.active_session do
      nil ->
        {:noreply, socket}

      session ->
        case DrivingTime.finalize(session, notes) do
          {:ok, finalized} ->
            if finalized.notes not in [nil, ""] do
              Task.start(fn ->
                FocusQuiz.generate_from_session(finalized, fn attempt ->
                  WydlmWeb.Endpoint.url() <> "/focus-quiz/#{attempt.id}"
                end)
              end)
            end

            {:noreply,
             socket
             |> put_flash(:info, "Session saved.")
             |> push_navigate(to: ~p"/drive/log?teen_id=#{finalized.teen_id}")}

          {:error, _} ->
            {:noreply, put_flash(socket, :error, "Couldn't save the session.")}
        end
    end
  end

  def handle_event("discard_timer", _params, socket) do
    case socket.assigns.active_session do
      nil ->
        {:noreply, socket}

      session ->
        DrivingTime.discard(session)

        {:noreply,
         socket
         |> put_flash(:info, "Session discarded.")
         |> assign(:active_session, nil)
         |> assign(:timer_state, :idle)}
    end
  end

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_scope={@current_scope}>
      <div class="space-y-6">
        <div class="flex items-start justify-between gap-3">
          <div>
            <.header>
              Start a session
              <:subtitle>Record supervised driving time for a linked teen.</:subtitle>
            </.header>
          </div>
          <.link navigate={~p"/drive/log"} class="btn btn-sm btn-ghost">Driving log</.link>
        </div>

        <.timer_card :if={@active_session} state={@timer_state} session={@active_session} />

        <div :if={@teens == []} class="card card-border bg-base-100">
          <div class="card-body py-4 text-sm text-neutral">
            No teens linked yet.
            <.link navigate={~p"/family"} class="font-semibold text-brand hover:underline">
              Link a teen
            </.link>
            to start logging driving time.
          </div>
        </div>

        <section :if={length(@teens) > 1}>
          <h2 class="mb-2 text-sm font-semibold uppercase tracking-wider text-neutral">Teen</h2>

          <div id="teen-picker" class="flex flex-wrap gap-2">
            <button
              :for={teen <- @teens}
              type="button"
              class={teen_button_class(@selected_teen, teen)}
              phx-click="select_teen"
              phx-value-teen-id={teen.id}
            >
              {teen.email}
            </button>
          </div>
        </section>

        <.start_panel :if={@selected_teen && !@active_session} selected_teen={@selected_teen} />
      </div>

      <.manual_modal
        :if={@manual_modal_open}
        manual_form={@manual_form}
        create_another={@create_another}
      />
    </Layouts.app>

    <script :type={Phoenix.LiveView.ColocatedHook} name=".DrivingTimer">
      export default {
        mounted() {
          const start = Number(this.el.dataset.startedAt)
          const span = this.el.querySelector("[data-elapsed]")
          const tick = () => {
            const total = Math.max(0, Math.floor((Date.now() - start) / 1000))
            const h = Math.floor(total / 3600)
            const m = Math.floor((total % 3600) / 60)
            const s = total % 60
            const pad = (n) => String(n).padStart(2, "0")
            span.textContent = `${pad(h)}:${pad(m)}:${pad(s)}`
          }
          tick()
          this.interval = setInterval(tick, 1000)
        },
        destroyed() {
          clearInterval(this.interval)
        }
      }
    </script>
    """
  end

  defp timer_card(assigns) do
    ~H"""
    <section id="timer-card" class="card card-border bg-base-100">
      <div class="card-body">
        <div class="flex items-center justify-between">
          <h2 class="card-title text-base">Timer</h2>
          <span class="badge badge-soft">{@session.teen.email}</span>
        </div>

        <%= case @state do %>
          <% :recording -> %>
            <p class="text-sm text-neutral">
              Recording driving time since {started_at_string(@session.started_at)}.
            </p>

            <div
              id="driving-timer"
              phx-hook=".DrivingTimer"
              data-started-at={to_ms(@session.started_at)}
            >
              <p class="font-mono text-4xl font-bold tabular-nums">
                <span data-elapsed>--:--:--</span>
              </p>
            </div>

            <button type="button" class="btn btn-primary w-full" phx-click="stop_timer">Stop</button>
          <% :confirming -> %>
            <p class="text-sm text-neutral">
              Recorded {format_minutes(elapsed_minutes(@session))} of {String.capitalize(
                @session.kind
              )} driving.
            </p>
            <p class="text-sm">Finalize this session?</p>
            <div class="flex flex-wrap gap-2">
              <button type="button" class="btn btn-primary flex-1" phx-click="finalize_timer">
                Finalize session
              </button>
              <button type="button" class="btn btn-ghost" phx-click="discard_timer">Discard</button>
            </div>
          <% :notes -> %>
            <p class="text-sm text-neutral">Add an optional note, then save.</p>
            <form id="timer-notes-form" phx-submit="save_notes" class="space-y-3">
              <textarea
                name="notes"
                rows="3"
                class="textarea w-full"
                placeholder="Add a note (optional)"
                phx-mounted={JS.focus()}
              ></textarea>
              <div class="flex gap-2">
                <button type="submit" class="btn btn-primary flex-1">Save session</button>
                <button type="button" class="btn btn-ghost" phx-click="cancel_finalize">Back</button>
              </div>
            </form>
        <% end %>
      </div>
    </section>
    """
  end

  defp start_panel(assigns) do
    ~H"""
    <div class="space-y-4">
      <section class="card card-border border-primary bg-base-100">
        <div class="card-body">
          <h2 class="card-title text-base">Start a driving session</h2>
          <p class="text-sm text-neutral">
            Record a live session for {@selected_teen.email} with a timer.
          </p>

          <form id="start-timer-form" phx-submit="start_timer" class="space-y-3">
            <div class="fieldset">
              <label class="label mb-1">Time of day</label>
              <select name="kind" class="select w-full">
                <option value="day">Day</option>
                <option value="night">Night</option>
              </select>
            </div>
            <button type="submit" class="btn btn-primary w-full">Start driving session</button>
          </form>
        </div>
      </section>

      <div class="text-center">
        <button type="button" class="btn btn-link" phx-click="open_manual" id="open-manual">
          Log a past session
        </button>
      </div>
    </div>
    """
  end

  defp manual_modal(assigns) do
    ~H"""
    <div
      id="manual-modal"
      class="modal modal-open"
      role="dialog"
      aria-modal="true"
      aria-labelledby="manual-modal-title"
    >
      <div class="modal-box">
        <div class="flex items-start justify-between gap-4">
          <h2 id="manual-modal-title" class="text-lg font-bold">Log a past session</h2>
          <button
            type="button"
            id="close-manual"
            class="btn btn-ghost btn-circle btn-sm"
            phx-click="close_manual"
            aria-label="Close"
          >
            <.icon name="hero-x-mark" class="size-5" />
          </button>
        </div>

        <p class="mt-1 text-sm text-neutral">Already finished driving? Add it manually.</p>

        <.form
          for={@manual_form}
          id="manual-form"
          phx-change="validate_manual"
          phx-submit="log_manual"
        >
          <div class="grid grid-cols-2 gap-3">
            <.input
              field={@manual_form[:date]}
              type="date"
              label="Date"
              required
              max={Date.to_string(local_today())}
              phx-mounted={JS.focus()}
            />
            <.input
              field={@manual_form[:duration_minutes]}
              type="number"
              label="Minutes"
              min="1"
              required
            />
          </div>
          <.input
            field={@manual_form[:kind]}
            type="select"
            label="Time of day"
            options={[Day: "day", Night: "night"]}
          />
          <.input field={@manual_form[:notes]} type="textarea" label="Note (optional)" />

          <label class="my-4 flex cursor-pointer items-center gap-3">
            <input
              type="checkbox"
              name="create_another"
              value="true"
              checked={@create_another}
              class="checkbox checkbox-sm"
            />
            <span class="text-sm">Create another</span>
          </label>

          <.button class="btn btn-primary w-full" phx-disable-with="Saving...">
            Log session
          </.button>
        </.form>
      </div>

      <div class="modal-backdrop cursor-pointer" phx-click="close_manual" aria-hidden="true"></div>
    </div>
    """
  end

  ## Helpers

  defp default_teen([teen]), do: teen
  defp default_teen(_), do: nil

  defp timer_state(nil), do: :idle
  defp timer_state(%DriveSession{status: "in_progress"}), do: :recording
  defp timer_state(%DriveSession{status: "stopped"}), do: :confirming
  defp timer_state(_), do: :idle

  defp new_manual_form do
    %DriveSession{}
    |> DriveSession.manual_changeset(%{})
    |> to_form(as: :session)
  end

  defp local_today do
    NaiveDateTime.local_now() |> NaiveDateTime.to_date()
  end

  defp elapsed_minutes(%DriveSession{started_at: s, ended_at: e})
       when not is_nil(s) and not is_nil(e) do
    max(1, round(DateTime.diff(e, s, :second) / 60))
  end

  defp elapsed_minutes(_), do: nil

  defp to_ms(%DateTime{} = dt), do: DateTime.to_unix(dt, :millisecond)

  defp started_at_string(%DateTime{} = dt) do
    Calendar.strftime(dt, "%B %-d, %Y at %-I:%M %p")
  end
end
