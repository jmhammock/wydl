defmodule WydlmWeb.DrivingTimeLiveTest do
  use WydlmWeb.ConnCase, async: false

  import Phoenix.LiveViewTest
  import Wydlm.AccountsFixtures
  import Wydlm.Fixtures

  alias Wydlm.DrivingTime

  setup do
    bank_with_questions(12)
    parent = parent_fixture()
    teen = teen_fixture()
    family_link_fixture(parent, teen)
    %{parent: parent, teen: teen}
  end

  test "a parent with a single teen has it selected without a picker", %{
    conn: conn,
    parent: parent
  } do
    conn = log_in_user(conn, parent)
    {:ok, lv, _html} = live(conn, ~p"/drive")

    refute has_element?(lv, "#teen-picker")
    assert has_element?(lv, "#start-timer-form")
    assert has_element?(lv, "#open-manual")
    refute has_element?(lv, "#manual-form")
  end

  test "a parent with multiple teens picks one", %{conn: conn, parent: parent, teen: teen} do
    other = teen_fixture()
    family_link_fixture(parent, other)

    conn = log_in_user(conn, parent)
    {:ok, lv, _html} = live(conn, ~p"/drive")

    assert has_element?(lv, "#teen-picker button", teen.email)
    refute has_element?(lv, "#start-timer-form")

    lv |> element("#teen-picker button", other.email) |> render_click()

    assert has_element?(lv, "#start-timer-form")
  end

  test "a parent with no teens sees a prompt", %{conn: conn} do
    conn = log_in_user(conn, parent_fixture())
    {:ok, lv, _html} = live(conn, ~p"/drive")

    assert render(lv) =~ "No teens linked yet"
  end

  test "a teen is redirected to the driving log", %{conn: conn, teen: teen} do
    conn = log_in_user(conn, teen)

    assert {:error, {:redirect, %{to: to}}} = live(conn, ~p"/drive")
    assert to == ~p"/drive/log"
  end

  test "logs a session manually", %{conn: conn, parent: parent, teen: teen} do
    conn = log_in_user(conn, parent)
    {:ok, lv, _html} = live(conn, ~p"/drive")

    lv |> element("#open-manual") |> render_click()
    assert has_element?(lv, "#manual-modal")

    lv
    |> form("#manual-form", session: %{date: "2026-11-23", duration_minutes: "45", kind: "day"})
    |> render_submit()

    assert DrivingTime.totals(teen) == %{total_minutes: 45, night_minutes: 0}
    refute has_element?(lv, "#manual-modal")
  end

  test "creating another session keeps the modal open and shows a notice", %{
    conn: conn,
    parent: parent,
    teen: teen
  } do
    conn = log_in_user(conn, parent)
    {:ok, lv, _html} = live(conn, ~p"/drive")

    lv |> element("#open-manual") |> render_click()

    result =
      lv
      |> form("#manual-form",
        session: %{date: "2026-11-23", duration_minutes: "30", kind: "day"},
        create_another: "true"
      )
      |> render_submit()

    assert result =~ "Session logged."
    assert has_element?(lv, "#manual-modal")
    assert has_element?(lv, "#manual-form input[name=create_another][checked]")

    assert DrivingTime.totals(teen) == %{total_minutes: 30, night_minutes: 0}
  end

  test "tracks the create-another checkbox on change", %{conn: conn, parent: parent} do
    conn = log_in_user(conn, parent)
    {:ok, lv, _html} = live(conn, ~p"/drive")

    lv |> element("#open-manual") |> render_click()

    lv
    |> element("#manual-form")
    |> render_change(%{"session" => %{"duration_minutes" => "15"}, "create_another" => "true"})

    assert has_element?(lv, "#manual-form input[name=create_another][checked]")
  end

  test "closes the manual modal", %{conn: conn, parent: parent} do
    conn = log_in_user(conn, parent)
    {:ok, lv, _html} = live(conn, ~p"/drive")

    lv |> element("#open-manual") |> render_click()
    assert has_element?(lv, "#manual-modal")

    lv |> element("#close-manual") |> render_click()

    refute has_element?(lv, "#manual-modal")
  end

  test "limits the manual date picker to today", %{conn: conn, parent: parent} do
    conn = log_in_user(conn, parent)
    {:ok, lv, _html} = live(conn, ~p"/drive")

    lv |> element("#open-manual") |> render_click()

    today = NaiveDateTime.local_now() |> NaiveDateTime.to_date() |> Date.to_string()
    assert has_element?(lv, ~s(#manual-form input[max="#{today}"]))
  end

  test "runs the timer flow through to a saved session", %{conn: conn, parent: parent, teen: teen} do
    conn = log_in_user(conn, parent)
    {:ok, lv, _html} = live(conn, ~p"/drive")

    lv |> form("#start-timer-form", %{kind: "night"}) |> render_submit()

    assert has_element?(lv, "#timer-card")
    assert render(lv) =~ "Recording driving time"

    lv |> element("#timer-card button", "Stop") |> render_click()

    assert has_element?(lv, "#timer-card button", "Finalize session")

    lv |> element("#timer-card button", "Finalize session") |> render_click()

    result = lv |> form("#timer-notes-form", %{notes: "Great drive"}) |> render_submit()

    assert {:ok, log_lv, _html} = follow_redirect(result, conn)
    assert render(log_lv) =~ "Great drive"

    sessions = DrivingTime.list_sessions(teen)
    assert length(sessions) == 1
    assert Enum.at(sessions, 0).kind == "night"
    assert Enum.at(sessions, 0).notes == "Great drive"
  end
end
