defmodule WydlmWeb.FocusQuizLiveTest do
  use WydlmWeb.ConnCase, async: false

  import Phoenix.LiveViewTest
  import Wydlm.AccountsFixtures
  import Wydlm.Fixtures

  alias Wydlm.DrivingTime
  alias Wydlm.FocusQuiz

  setup do
    bank_with_questions(12)

    parent = parent_fixture()
    teen = teen_fixture()
    family_link_fixture(parent, teen)

    {:ok, session} =
      DrivingTime.create_manual_session(parent, teen, %{
        date: ~D[2026-11-30],
        duration_minutes: 30,
        kind: "day",
        notes: "Needs practice with lane changes"
      })

    {:ok, attempt} = FocusQuiz.generate_from_session(session, &"http://example.com/#{&1.id}")

    %{parent: parent, teen: teen, attempt: attempt}
  end

  test "a teen takes their focus quiz and passes", %{conn: conn, teen: teen, attempt: attempt} do
    conn = log_in_user(conn, teen)
    {:ok, lv, _html} = live(conn, ~p"/focus-quiz/#{attempt.id}")

    assert render(lv) =~ "Question 1 of 10"

    lv = answer_all_correct(lv, 10)

    assert render(lv) =~ "Passed"
    assert render(lv) =~ "10 / 10"
    refute render(lv) =~ "Review"
  end

  test "failing shows the retry button and a review", %{conn: conn, teen: teen, attempt: attempt} do
    conn = log_in_user(conn, teen)
    {:ok, lv, _html} = live(conn, ~p"/focus-quiz/#{attempt.id}")

    lv = answer_all_wrong(lv, 10)

    assert render(lv) =~ "Not passed"
    assert has_element?(lv, "button", "Try again")
    assert render(lv) =~ "Review — 10 missed"
  end

  test "redirects when a different user opens the quiz", %{conn: conn, attempt: attempt} do
    conn = log_in_user(conn, user_fixture())

    assert {:error, {:redirect, %{to: to}}} = live(conn, ~p"/focus-quiz/#{attempt.id}")
    assert to == ~p"/drive/log"
  end

  test "redirects for a non-integer id", %{conn: conn, teen: teen} do
    conn = log_in_user(conn, teen)

    assert {:error, {:redirect, %{to: to}}} = live(conn, ~p"/focus-quiz/not-an-id")
    assert to == ~p"/drive/log"
  end

  test "the nav shows a badge when a focus quiz is pending", %{conn: conn, teen: teen} do
    conn = log_in_user(conn, teen)
    {:ok, _lv, html} = live(conn, ~p"/drive/log")

    assert html =~ "Focus quiz"
  end

  defp answer_all_correct(view, count) do
    Enum.each(1..count, fn _ ->
      view |> element("button", "A") |> render_click()
      render_click(view, "next")
    end)

    view
  end

  defp answer_all_wrong(view, count) do
    Enum.each(1..count, fn _ ->
      view |> element("button", "B") |> render_click()
      render_click(view, "next")
    end)

    view
  end
end
