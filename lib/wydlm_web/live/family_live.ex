defmodule WydlmWeb.FamilyLive do
  use WydlmWeb, :live_view

  alias Wydlm.Accounts.User
  alias Wydlm.Family

  @impl true
  def mount(_params, _session, socket) do
    user = socket.assigns.current_scope.user

    socket =
      socket
      |> assign(:user, user)
      |> assign(:teens, Family.list_teens(user))
      |> assign(:parents, Family.list_parents(user))
      |> assign(:invites, Family.list_invites(user))
      |> assign(:invite_form, to_form(%{}, as: :invite))

    {:ok, socket}
  end

  @impl true
  def handle_event("invite_parent", %{"invite" => %{"email" => email}}, socket) do
    invite(socket, fn ->
      Family.invite_parent(socket.assigns.user, email, &url(~p"/family/invites/#{&1}"))
    end)
  end

  def handle_event("invite_teen", %{"invite" => %{"email" => email}}, socket) do
    invite(socket, fn ->
      Family.invite_teen(socket.assigns.user, email, &url(~p"/family/invites/#{&1}"))
    end)
  end

  def handle_event("invite_parent_for_teen", %{"invite" => params}, socket) do
    teen = Enum.find(socket.assigns.teens, &(to_string(&1.id) == params["teen_id"]))

    invite(socket, fn ->
      if teen do
        Family.invite_parent_for_teen(
          socket.assigns.user,
          teen,
          params["email"],
          &url(~p"/family/invites/#{&1}")
        )
      else
        {:error, :not_linked}
      end
    end)
  end

  def handle_event("unlink", %{"teen-id" => teen_id}, socket) do
    teen = Enum.find(socket.assigns.teens, &(to_string(&1.id) == teen_id))

    socket =
      if teen do
        Family.unlink(socket.assigns.user, teen)

        socket
        |> assign(:teens, Family.list_teens(socket.assigns.user))
        |> put_flash(:info, "Unlinked #{teen.email}.")
      else
        socket
      end

    {:noreply, socket}
  end

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_scope={@current_scope}>
      <div class="space-y-6">
        <div>
          <.header>
            Family
            <:subtitle>
              <%= if User.teen?(@user) do %>
                Invite a parent to log your driving time.
              <% else %>
                Invite a teen or another parent to link accounts.
              <% end %>
            </:subtitle>
          </.header>
        </div>

        <section>
          <h2 class="mb-3 text-sm font-semibold uppercase tracking-wider text-neutral">
            {if User.teen?(@user), do: "Your parents", else: "Your teens"}
          </h2>

          <div :if={User.teen?(@user) and @parents == []} class="card card-border bg-base-100">
            <div class="card-body py-4 text-sm text-neutral">
              No parents linked yet. Invite one below.
            </div>
          </div>

          <div :if={!User.teen?(@user) and @teens == []} class="card card-border bg-base-100">
            <div class="card-body py-4 text-sm text-neutral">
              No teens linked yet. Invite a teen below.
            </div>
          </div>

          <div :if={User.teen?(@user)} class="space-y-2">
            <div :for={parent <- @parents} class="card card-border bg-base-100">
              <div class="card-body py-3 text-sm">{parent.email}</div>
            </div>
          </div>

          <div :if={!User.teen?(@user)} class="space-y-2">
            <div :for={teen <- @teens} class="card card-border bg-base-100">
              <div class="card-body flex-row items-center justify-between gap-3 py-3">
                <span class="text-sm">{teen.email}</span>
                <button
                  type="button"
                  class="btn btn-ghost btn-sm text-error"
                  phx-click="unlink"
                  phx-value-teen-id={teen.id}
                >
                  Unlink
                </button>
              </div>
            </div>
          </div>
        </section>

        <section>
          <h2 class="mb-3 text-sm font-semibold uppercase tracking-wider text-neutral">
            Invite
          </h2>

          <div :if={User.teen?(@user)} class="card card-border bg-base-100">
            <div class="card-body">
              <.form for={@invite_form} id="invite-parent-form" phx-submit="invite_parent">
                <.input
                  field={@invite_form[:email]}
                  id="invite-parent-email"
                  type="email"
                  label="Parent's email"
                  required
                />
                <.button class="btn btn-primary w-full">Invite a parent</.button>
              </.form>
            </div>
          </div>

          <div :if={!User.teen?(@user)} class="space-y-4">
            <div class="card card-border bg-base-100">
              <div class="card-body">
                <.form for={@invite_form} id="invite-teen-form" phx-submit="invite_teen">
                  <.input
                    field={@invite_form[:email]}
                    id="invite-teen-email"
                    type="email"
                    label="Teen's email"
                    required
                  />
                  <.button class="btn btn-primary w-full">Invite a teen</.button>
                </.form>
              </div>
            </div>

            <div :if={@teens != []} class="card card-border bg-base-100">
              <div class="card-body">
                <.form
                  for={@invite_form}
                  id="invite-parent-for-teen-form"
                  phx-submit="invite_parent_for_teen"
                >
                  <.input
                    field={@invite_form[:teen_id]}
                    id="invite-coparent-teen"
                    type="select"
                    label="Teen"
                    options={Enum.map(@teens, &{&1.email, &1.id})}
                    required
                  />
                  <.input
                    field={@invite_form[:email]}
                    id="invite-coparent-email"
                    type="email"
                    label="Parent's email"
                    required
                  />
                  <.button class="btn btn-primary w-full">Invite another parent</.button>
                </.form>
              </div>
            </div>
          </div>
        </section>

        <section :if={@invites != []}>
          <h2 class="mb-3 text-sm font-semibold uppercase tracking-wider text-neutral">
            Pending invitations
          </h2>

          <div class="space-y-2">
            <div :for={invite <- @invites} class="card card-border bg-base-100">
              <div class="card-body py-3 text-sm">
                <div class="flex items-center justify-between gap-3">
                  <span>{invite.invited_email}</span>
                  <span class="badge badge-soft capitalize">{invite.invitee_role}</span>
                </div>
              </div>
            </div>
          </div>
        </section>
      </div>
    </Layouts.app>
    """
  end

  defp invite(socket, fun) do
    user = socket.assigns.user

    case fun.() do
      {:ok, _invite} ->
        {:noreply,
         socket
         |> put_flash(:info, "Invitation sent.")
         |> assign(:invites, Family.list_invites(user))
         |> assign(:invite_form, to_form(%{}, as: :invite))}

      {:error, %Ecto.Changeset{} = changeset} ->
        {:noreply, assign(socket, :invite_form, to_form(changeset, as: :invite))}

      {:error, _} ->
        {:noreply, put_flash(socket, :error, "Invitation could not be sent.")}
    end
  end
end
