defmodule Wydlm.Accounts.UserNotifier do
  import Swoosh.Email

  alias Wydlm.Mailer
  alias Wydlm.Accounts.User

  # The verified sender address, configurable via the :mailer_from env.
  defp mailer_from do
    {"Wydlm", Application.get_env(:wydlm, :mailer_from, "contact@example.com")}
  end

  # Delivers the email using the application mailer.
  defp deliver(recipient, subject, body) do
    email =
      new()
      |> to(recipient)
      |> from(mailer_from())
      |> subject(subject)
      |> text_body(body)

    with {:ok, _metadata} <- Mailer.deliver(email) do
      {:ok, email}
    end
  end

  @doc """
  Deliver instructions to update a user email.
  """
  def deliver_update_email_instructions(user, url) do
    deliver(user.email, "Update email instructions", """

    ==============================

    Hi #{user.email},

    You can change your email by visiting the URL below:

    #{url}

    If you didn't request this change, please ignore this.

    ==============================
    """)
  end

  @doc """
  Deliver instructions to log in with a magic link.
  """
  def deliver_login_instructions(user, url) do
    case user do
      %User{confirmed_at: nil} -> deliver_confirmation_instructions(user, url)
      _ -> deliver_magic_link_instructions(user, url)
    end
  end

  defp deliver_magic_link_instructions(user, url) do
    deliver(user.email, "Log in instructions", """

    ==============================

    Hi #{user.email},

    You can log into your account by visiting the URL below:

    #{url}

    If you didn't request this email, please ignore this.

    ==============================
    """)
  end

  defp deliver_confirmation_instructions(user, url) do
    deliver(user.email, "Confirmation instructions", """

    ==============================

    Hi #{user.email},

    You can confirm your account by visiting the URL below:

    #{url}

    If you didn't create an account with us, please ignore this.

    ==============================
    """)
  end

  @doc """
  Deliver an invitation to link a family account.
  """
  def deliver_family_invite(inviter, invited_email, url) do
    deliver(invited_email, "You're invited to link accounts", """

    ==============================

    Hi,

    #{inviter.email} invited you to link accounts on Driver Test so you can
    log and review driving time together.

    Click the link below to accept:

    #{url}

    If you weren't expecting this, you can ignore this email.

    ==============================
    """)
  end
end
