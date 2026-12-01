defmodule WydlmWeb.DrivingLogLiveTest do
  use WydlmWeb.ConnCase, async: false

  import Phoenix.LiveViewTest
  import Wydlm.AccountsFixtures

  alias Wydlm.DrivingTime

  setup do
    parent = parent_fixture()
    teen = teen_fixture()
    family_link_fixture(parent, teen)
    %{parent: parent, teen: teen}
  end

  test "a teen sees their own progress and sessions", %{conn: conn, parent: parent, teen: teen} do
    DrivingTime.create_manual_session(parent, teen, %{
      date: ~D[2026-11-23],
      duration_minutes: 30,
      kind: "day"
    })

    conn = log_in_user(conn, teen)
    {:ok, _lv, html} = live(conn, ~p"/drive/log")

    assert html =~ "Driving log"
    assert html =~ "Progress"
    assert html =~ "30m"
  end

  test "a parent sees a linked teen's log", %{conn: conn, parent: parent} do
    conn = log_in_user(conn, parent)
    {:ok, lv, html} = live(conn, ~p"/drive/log")

    assert html =~ "Driving log"
    refute has_element?(lv, "#teen-picker")
    assert render(lv) =~ "Progress"
  end

  test "a parent with no teens sees a prompt", %{conn: conn} do
    conn = log_in_user(conn, parent_fixture())
    {:ok, _lv, html} = live(conn, ~p"/drive/log")

    assert html =~ "No teens linked yet"
  end

  test "a parent can switch between teens", %{conn: conn, parent: parent} do
    other = teen_fixture()
    family_link_fixture(parent, other)

    conn = log_in_user(conn, parent)
    {:ok, lv, _html} = live(conn, ~p"/drive/log")

    lv |> element("#teen-picker button", other.email) |> render_click()

    assert render(lv) =~ other.email
  end
end
