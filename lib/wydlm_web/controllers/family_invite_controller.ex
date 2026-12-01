defmodule WydlmWeb.FamilyInviteController do
  use WydlmWeb, :controller

  alias Wydlm.Accounts
  alias Wydlm.Family

  def accept(conn, %{"token" => token}) do
    if user = conn.assigns.current_scope && conn.assigns.current_scope.user do
      accept_for_user(conn, token, user)
    else
      accept_without_account(conn, token)
    end
  end

  defp accept_for_user(conn, token, user) do
    case Family.accept_invite(token, user) do
      {:ok, _link} ->
        conn
        |> put_flash(:info, "Accounts linked.")
        |> redirect(to: ~p"/family")

      {:error, :role_mismatch} ->
        conn
        |> put_flash(:error, "This invitation is for a different account type.")
        |> redirect(to: ~p"/family")

      {:error, :email_mismatch} ->
        conn
        |> put_flash(:error, "This invitation was sent to a different email address.")
        |> redirect(to: ~p"/family")

      {:error, _} ->
        conn
        |> put_flash(:error, "This invitation is invalid or has expired.")
        |> redirect(to: ~p"/family")
    end
  end

  # The invitee isn't logged in yet. Remember where they were headed, then send
  # them to log in (if they already have an account) or register (if they don't),
  # so they can come back and finish accepting the invite.
  defp accept_without_account(conn, token) do
    case Family.get_invite_by_token(token) do
      nil ->
        conn
        |> put_flash(:error, "This invitation is invalid or has expired.")
        |> redirect(to: ~p"/users/log-in")

      invite ->
        conn =
          conn
          |> put_session(:user_return_to, ~p"/family/invites/#{token}")
          |> put_session(:family_invite_token, token)

        if Accounts.get_user_by_email(invite.invited_email) do
          conn
          |> put_flash(:info, "Log in to accept the invitation.")
          |> redirect(to: ~p"/users/log-in")
        else
          conn
          |> put_flash(:info, "Create an account to accept the invitation.")
          |> redirect(to: ~p"/users/register")
        end
    end
  end
end
