defmodule WydlmWeb.FamilyLiveTest do
  use WydlmWeb.ConnCase, async: false

  import Phoenix.LiveViewTest
  import Wydlm.AccountsFixtures

  alias Wydlm.Family

  test "a teen sees their linked parents and the parent invite form", %{conn: conn} do
    teen = teen_fixture()
    parent = parent_fixture()
    family_link_fixture(parent, teen)

    conn = log_in_user(conn, teen)
    {:ok, lv, _html} = live(conn, ~p"/family")

    assert render(lv) =~ parent.email
    assert has_element?(lv, "#invite-parent-form")
  end

  test "a parent sees linked teens and both invite forms", %{conn: conn} do
    parent = parent_fixture()
    teen = teen_fixture()
    family_link_fixture(parent, teen)

    conn = log_in_user(conn, parent)
    {:ok, lv, _html} = live(conn, ~p"/family")

    assert render(lv) =~ teen.email
    assert has_element?(lv, "#invite-teen-form")
    assert has_element?(lv, "#invite-parent-for-teen-form")
  end

  test "a teen sends a parent invite", %{conn: conn} do
    teen = teen_fixture()
    conn = log_in_user(conn, teen)
    {:ok, lv, _html} = live(conn, ~p"/family")

    lv
    |> form("#invite-parent-form", invite: %{email: "parent@example.com"})
    |> render_submit()

    assert render(lv) =~ "Invitation sent."

    assert [%{invited_email: "parent@example.com", invitee_role: "parent"}] =
             Family.list_invites(teen)
  end

  test "a parent sends a teen invite", %{conn: conn} do
    parent = parent_fixture()
    conn = log_in_user(conn, parent)
    {:ok, lv, _html} = live(conn, ~p"/family")

    lv |> form("#invite-teen-form", invite: %{email: "teen@example.com"}) |> render_submit()

    assert [%{invited_email: "teen@example.com", invitee_role: "teen"}] =
             Family.list_invites(parent)
  end

  test "a parent invites a co-parent for a linked teen", %{conn: conn} do
    parent = parent_fixture()
    teen = teen_fixture()
    family_link_fixture(parent, teen)

    conn = log_in_user(conn, parent)
    {:ok, lv, _html} = live(conn, ~p"/family")

    lv
    |> form("#invite-parent-for-teen-form",
      invite: %{email: "coparent@example.com", teen_id: teen.id}
    )
    |> render_submit()

    assert [%{invited_email: "coparent@example.com", invitee_role: "parent"}] =
             Family.list_invites(parent)
  end
end
