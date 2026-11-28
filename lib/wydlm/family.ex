defmodule Wydlm.Family do
  @moduledoc """
  The Family context: parent/teen links and invitations.

  A link is a `FamilyLink` between a parent account and a teen account. Links
  are created by accepting an invitation (`FamilyInvite`), which may be sent in
  either direction:

    * a teen invites a parent
    * a parent invites a teen
    * a parent invites another parent for a specific linked teen
  """

  import Ecto.Query, warn: false

  alias Wydlm.Accounts.{User, UserNotifier}
  alias Wydlm.Family.{FamilyInvite, FamilyLink}
  alias Wydlm.Repo

  @hash_algorithm :sha256
  @rand_size 32
  @invite_validity_in_days 7

  ## Links

  @doc "Whether the given parent is linked to the given teen."
  def linked?(parent_id, teen_id) do
    Repo.exists?(
      from l in FamilyLink,
        where: l.parent_id == ^parent_id and l.teen_id == ^teen_id
    )
  end

  @doc "The teens linked to the given parent."
  def list_teens(%User{} = parent) do
    from(l in FamilyLink,
      where: l.parent_id == ^parent.id,
      preload: [:teen],
      order_by: [asc: l.id]
    )
    |> Repo.all()
    |> Enum.map(& &1.teen)
  end

  @doc "The parents linked to the given teen."
  def list_parents(%User{} = teen) do
    from(l in FamilyLink,
      where: l.teen_id == ^teen.id,
      preload: [:parent],
      order_by: [asc: l.id]
    )
    |> Repo.all()
    |> Enum.map(& &1.parent)
  end

  @doc "Removes the link between the given parent and teen."
  def unlink(%User{} = parent, %User{} = teen) do
    Repo.delete_all(
      from(l in FamilyLink, where: l.parent_id == ^parent.id and l.teen_id == ^teen.id)
    )

    :ok
  end

  ## Invitations

  @doc "A teen invites a parent. The teen is the linked teen."
  def invite_parent(%User{} = teen, email, url_fun)
      when is_function(url_fun, 1) do
    if User.teen?(teen) do
      create_invite(teen, "parent", teen.id, email, url_fun)
    else
      {:error, :not_a_teen}
    end
  end

  @doc "A parent invites a teen. The teen does not have an account yet."
  def invite_teen(%User{} = parent, email, url_fun)
      when is_function(url_fun, 1) do
    if User.parent?(parent) do
      create_invite(parent, "teen", nil, email, url_fun)
    else
      {:error, :not_a_parent}
    end
  end

  @doc "A parent invites another parent to co-manage a linked teen."
  def invite_parent_for_teen(%User{} = parent, %User{} = teen, email, url_fun)
      when is_function(url_fun, 1) do
    if User.parent?(parent) and linked?(parent.id, teen.id) do
      create_invite(parent, "parent", teen.id, email, url_fun)
    else
      {:error, :not_linked}
    end
  end

  @doc "The invites a user has sent."
  def list_invites(%User{} = inviter) do
    from(i in FamilyInvite,
      where: i.inviter_id == ^inviter.id,
      order_by: [desc: i.inserted_at]
    )
    |> Repo.all()
  end

  @doc """
  Looks up a non-expired invite by its raw (emailed) token, or `nil`.

  Unlike `accept_invite/2`, this does not require a user and does not validate
  email or role, so callers can inspect an invite before the invitee has an
  account.
  """
  def get_invite_by_token(token) when is_binary(token) do
    with {:ok, decoded} <- Base.url_decode64(token, padding: false) do
      hashed = :crypto.hash(@hash_algorithm, decoded)
      get_invite_by_hashed_token(hashed)
    else
      :error -> nil
    end
  end

  @doc """
  Accepts an invitation on behalf of `user`.

  Returns `{:ok, %FamilyLink{}}` or `{:error, :not_found | :invalid_token |
  :email_mismatch | :role_mismatch}`.
  """
  def accept_invite(token, %User{} = user) do
    with {:ok, decoded} <- Base.url_decode64(token, padding: false) do
      hashed = :crypto.hash(@hash_algorithm, decoded)

      case get_invite_by_hashed_token(hashed) do
        nil ->
          {:error, :not_found}

        invite ->
          cond do
            not email_match?(invite, user) -> {:error, :email_mismatch}
            not role_match?(invite, user) -> {:error, :role_mismatch}
            true -> accept(invite, user)
          end
      end
    else
      :error -> {:error, :invalid_token}
    end
  end

  defp create_invite(inviter, invitee_role, teen_id, invited_email, url_fun) do
    token = :crypto.strong_rand_bytes(@rand_size)
    hashed = :crypto.hash(@hash_algorithm, token)
    encoded = Base.url_encode64(token, padding: false)

    invite = %FamilyInvite{
      inviter_id: inviter.id,
      invitee_role: invitee_role,
      teen_id: teen_id,
      token: hashed
    }

    case FamilyInvite.changeset(invite, %{invited_email: invited_email}) |> Repo.insert() do
      {:ok, invite} ->
        UserNotifier.deliver_family_invite(inviter, invite.invited_email, url_fun.(encoded))
        {:ok, invite}

      {:error, changeset} ->
        {:error, changeset}
    end
  end

  defp get_invite_by_hashed_token(hashed) do
    from(i in FamilyInvite,
      where: i.token == ^hashed,
      where: i.inserted_at > ago(@invite_validity_in_days, "day")
    )
    |> Repo.one()
  end

  defp email_match?(invite, user) do
    String.downcase(invite.invited_email) == String.downcase(user.email)
  end

  defp role_match?(invite, user), do: invite.invitee_role == user.role

  defp accept(invite, user) do
    Repo.transaction(fn ->
      link = ensure_link!(invite, user)
      Repo.delete!(invite)
      link
    end)
  end

  defp ensure_link!(invite, user) do
    {parent_id, teen_id} =
      case invite.invitee_role do
        "parent" -> {user.id, invite.teen_id}
        "teen" -> {invite.inviter_id, user.id}
      end

    existing = Repo.get_by(FamilyLink, parent_id: parent_id, teen_id: teen_id)

    if existing do
      existing
    else
      Repo.insert!(%FamilyLink{parent_id: parent_id, teen_id: teen_id})
    end
  end
end
