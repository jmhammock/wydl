defmodule WydlmWeb.DrivingLogLive do
  use WydlmWeb, :live_view

  import WydlmWeb.DrivingTimeComponents

  alias Wydlm.Accounts.User
  alias Wydlm.DrivingTime
  alias Wydlm.Family
  alias Wydlm.FocusQuiz

  @impl true
  def mount(params, _session, socket) do
    user = socket.assigns.current_scope.user

    socket =
      if User.parent?(user) do
        teens = Family.list_teens(user)

        socket
        |> assign(:role, :parent)
        |> assign(:teens, teens)
        |> assign(:selected_teen, select_teen(teens, params["teen_id"]))
      else
        socket
        |> assign(:role, :teen)
        |> assign(:teens, [])
        |> assign(:selected_teen, user)
      end
      |> assign_log_data()

    {:ok, socket}
  end

  @impl true
  def handle_event("select_teen", %{"teen-id" => id}, socket) do
    teen = Enum.find(socket.assigns.teens, &(to_string(&1.id) == id))

    {:noreply,
     socket
     |> assign(:selected_teen, teen || socket.assigns.selected_teen)
     |> assign_log_data()}
  end

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_scope={@current_scope}>
      <div class="space-y-6">
        <div class="flex items-start justify-between gap-3">
          <div>
            <.header>
              Driving log
              <:subtitle>
                <%= if @role == :parent do %>
                  Review a linked teen's logged driving time.
                <% else %>
                  Your logged driving time.
                <% end %>
              </:subtitle>
            </.header>
          </div>
          <.link :if={@role == :parent} navigate={~p"/drive"} class="btn btn-sm btn-ghost">
            Start a session
          </.link>
        </div>

        <%= if @role == :parent do %>
          <div :if={@teens == []} class="card card-border bg-base-100">
            <div class="card-body py-4 text-sm text-neutral">
              No teens linked yet.
              <.link navigate={~p"/family"} class="font-semibold text-brand hover:underline">
                Link a teen
              </.link>
              to start logging driving time.
            </div>
          </div>

          <div :if={length(@teens) > 1} id="teen-picker" class="flex flex-wrap gap-2">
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
        <% end %>

        <div :if={@role == :parent && @unresolved_focus_quiz} class="alert alert-info">
          <.icon name="hero-information-circle" class="size-6 shrink-0" />
          <span class="text-sm">
            Your teen still needs to pass their focus quiz before their next drive.
          </span>
        </div>

        <.progress :if={@totals} totals={@totals} />
        <.sessions sessions={@sessions} />
      </div>
    </Layouts.app>
    """
  end

  defp select_teen(teens, nil), do: List.first(teens)

  defp select_teen(teens, id) do
    Enum.find(teens, &(to_string(&1.id) == id)) || List.first(teens)
  end

  defp assign_log_data(socket) do
    case socket.assigns.selected_teen do
      nil ->
        socket
        |> assign(:totals, nil)
        |> assign(:sessions, [])
        |> assign(:unresolved_focus_quiz, nil)

      teen ->
        socket
        |> assign(:totals, DrivingTime.totals(teen))
        |> assign(:sessions, DrivingTime.list_sessions(teen))
        |> assign(:unresolved_focus_quiz, FocusQuiz.unresolved_attempt(teen.id))
    end
  end
end
