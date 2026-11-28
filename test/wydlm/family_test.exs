defmodule Wydlm.FamilyTest do
  use Wydlm.DataCase

  alias Wydlm.Family
  alias Wydlm.Family.{FamilyInvite, FamilyLink}

  import Wydlm.AccountsFixtures

  describe "linked?/2" do
    test "returns false when no link exists" do
      parent = parent_fixture()
      teen = teen_fixture()

      refute Family.linked?(parent.id, teen.id)
    end

    test "returns true when a link exists" do
      parent = parent_fixture()
      teen = teen_fixture()
      family_link_fixture(parent, teen)

      assert Family.linked?(parent.id, teen.id)
    end
  end

  describe "list_teens/1 and list_parents/1" do
    test "returns linked users" do
      parent = parent_fixture()
      teen = teen_fixture()
      family_link_fixture(parent, teen)

      assert [%{id: teen_id}] = Family.list_teens(parent)
      assert teen_id == teen.id

      assert [%{id: parent_id}] = Family.list_parents(teen)
      assert parent_id == parent.id
    end
  end

  describe "unlink/2" do
    test "removes the link" do
      parent = parent_fixture()
      teen = teen_fixture()
      family_link_fixture(parent, teen)

      assert :ok = Family.unlink(parent, teen)
      refute Family.linked?(parent.id, teen.id)
    end
  end

  describe "invite_parent/3" do
    test "a teen can invite a parent" do
      teen = teen_fixture()

      assert {:ok, %FamilyInvite{invitee_role: "parent", teen_id: teen_id}} =
               Family.invite_parent(teen, unique_user_email(), fn _ -> "url" end)

      assert teen_id == teen.id
    end

    test "a parent cannot invite a parent without a teen" do
      parent = parent_fixture()

      assert {:error, :not_a_teen} =
               Family.invite_parent(parent, unique_user_email(), fn _ -> "url" end)
    end
  end

  describe "invite_teen/3" do
    test "a parent can invite a teen" do
      parent = parent_fixture()

      assert {:ok, %FamilyInvite{invitee_role: "teen", teen_id: nil}} =
               Family.invite_teen(parent, unique_user_email(), fn _ -> "url" end)
    end

    test "a teen cannot invite a teen" do
      teen = teen_fixture()

      assert {:error, :not_a_parent} =
               Family.invite_teen(teen, unique_user_email(), fn _ -> "url" end)
    end
  end

  describe "invite_parent_for_teen/4" do
    test "a parent can invite a co-parent for a linked teen" do
      parent = parent_fixture()
      teen = teen_fixture()
      family_link_fixture(parent, teen)

      assert {:ok, %FamilyInvite{invitee_role: "parent", teen_id: teen_id}} =
               Family.invite_parent_for_teen(parent, teen, unique_user_email(), fn _ -> "url" end)

      assert teen_id == teen.id
    end

    test "a parent cannot invite a co-parent for an unlinked teen" do
      parent = parent_fixture()
      teen = teen_fixture()

      assert {:error, :not_linked} =
               Family.invite_parent_for_teen(parent, teen, unique_user_email(), fn _ -> "url" end)
    end
  end

  describe "get_invite_by_token/1" do
    test "returns the invite for a valid token" do
      parent = parent_fixture()
      email = unique_user_email()
      token = invite_token(fn url_fun -> Family.invite_teen(parent, email, url_fun) end)

      assert %FamilyInvite{invited_email: ^email, invitee_role: "teen"} =
               Family.get_invite_by_token(token)
    end

    test "returns nil for an unknown token" do
      assert Family.get_invite_by_token("!!!") == nil
    end
  end

  describe "accept_invite/2" do
    test "links a teen and an invited parent" do
      teen = teen_fixture()
      parent_email = unique_user_email()
      token = invite_token(fn url_fun -> Family.invite_parent(teen, parent_email, url_fun) end)

      parent = parent_fixture(email: parent_email)

      assert {:ok, %FamilyLink{}} = Family.accept_invite(token, parent)
      assert Family.linked?(parent.id, teen.id)
      refute Repo.get_by(FamilyInvite, invited_email: parent_email)
    end

    test "links an invited teen to an inviting parent" do
      parent = parent_fixture()
      teen_email = unique_user_email()
      token = invite_token(fn url_fun -> Family.invite_teen(parent, teen_email, url_fun) end)

      teen = teen_fixture(email: teen_email)

      assert {:ok, %FamilyLink{}} = Family.accept_invite(token, teen)
      assert Family.linked?(parent.id, teen.id)
    end

    test "links an invited co-parent to the shared teen" do
      parent = parent_fixture()
      teen = teen_fixture()
      family_link_fixture(parent, teen)

      co_parent_email = unique_user_email()

      token =
        invite_token(fn url_fun ->
          Family.invite_parent_for_teen(parent, teen, co_parent_email, url_fun)
        end)

      co_parent = parent_fixture(email: co_parent_email)

      assert {:ok, %FamilyLink{}} = Family.accept_invite(token, co_parent)
      assert Family.linked?(co_parent.id, teen.id)
    end

    test "rejects a user whose email does not match" do
      teen = teen_fixture()

      token =
        invite_token(fn url_fun -> Family.invite_parent(teen, unique_user_email(), url_fun) end)

      parent = parent_fixture()

      assert {:error, :email_mismatch} = Family.accept_invite(token, parent)
    end

    test "rejects a user whose role does not match" do
      teen = teen_fixture()
      invited_email = unique_user_email()
      token = invite_token(fn url_fun -> Family.invite_parent(teen, invited_email, url_fun) end)

      # Same email, but a teen trying to accept a parent invite.
      teen2 = teen_fixture(email: invited_email)

      assert {:error, :role_mismatch} = Family.accept_invite(token, teen2)
    end

    test "rejects an invalid token" do
      parent = parent_fixture()

      assert {:error, :invalid_token} = Family.accept_invite("!!!", parent)
    end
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
