defmodule WydlmWeb.FamilyInviteControllerTest do
  use WydlmWeb.ConnCase, async: false

  import Wydlm.AccountsFixtures

  alias Wydlm.Family

  test "accepts a valid invite and redirects to family", %{conn: conn} do
    teen = teen_fixture()
    parent_email = unique_user_email()
    token = invite_token(fn url_fun -> Family.invite_parent(teen, parent_email, url_fun) end)

    parent = parent_fixture(email: parent_email)
    conn = log_in_user(conn, parent)

    conn = get(conn, ~p"/family/invites/#{token}")

    assert redirected_to(conn) == ~p"/family"
    assert Family.linked?(parent.id, teen.id)
  end

  test "redirects unauthenticated users to log in", %{conn: conn} do
    conn = get(conn, ~p"/family/invites/sometoken")

    assert redirected_to(conn) == ~p"/users/log-in"
  end

  test "redirects an accountless teen invitee to register", %{conn: conn} do
    parent = parent_fixture()
    teen_email = unique_user_email()
    token = invite_token(fn url_fun -> Family.invite_teen(parent, teen_email, url_fun) end)

    conn = get(conn, ~p"/family/invites/#{token}")

    assert redirected_to(conn) == ~p"/users/register"
    assert get_session(conn, :user_return_to) == ~p"/family/invites/#{token}"
    assert get_session(conn, :family_invite_token) == token
  end

  test "redirects an invitee with an existing account to log in", %{conn: conn} do
    teen = teen_fixture()
    parent_email = unique_user_email()
    token = invite_token(fn url_fun -> Family.invite_parent(teen, parent_email, url_fun) end)

    # The invited parent already has an account.
    parent_fixture(email: parent_email)

    conn = get(conn, ~p"/family/invites/#{token}")

    assert redirected_to(conn) == ~p"/users/log-in"
    assert get_session(conn, :user_return_to) == ~p"/family/invites/#{token}"
  end

  test "shows an error for an invalid token", %{conn: conn} do
    conn = log_in_user(conn, parent_fixture())

    conn = get(conn, ~p"/family/invites/badtoken")

    assert redirected_to(conn) == ~p"/family"
    assert Phoenix.Flash.get(conn.assigns.flash, :error) =~ "invalid or has expired"
  end

  defp invite_token(fun) do
    {:ok, _invite} =
      fun.(fn token ->
        send(self(), {:invite_token, token})
        "https://example.com/#{token}"
      end)

    assert_receive {:invite_token, token}
    token
  end
end
