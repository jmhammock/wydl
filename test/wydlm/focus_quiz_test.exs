defmodule Wydlm.FocusQuizTest do
  use Wydlm.DataCase

  import Wydlm.AccountsFixtures
  import Wydlm.Fixtures

  alias Wydlm.DrivingTime
  alias Wydlm.FocusQuiz
  alias Wydlm.Quiz.Attempt
  alias Wydlm.Repo

  setup do
    bank_with_questions(12)
    :ok
  end

  defp log_session_with_notes(parent, teen) do
    {:ok, session} =
      DrivingTime.create_manual_session(parent, teen, %{
        date: ~D[2026-11-30],
        duration_minutes: 30,
        kind: "day",
        notes: "Needs practice with lane changes"
      })

    session
  end

  defp linked_pair do
    parent = parent_fixture()
    teen = teen_fixture()
    family_link_fixture(parent, teen)
    %{parent: parent, teen: teen}
  end

  describe "generate_from_session/2" do
    test "creates an assigned focus quiz for the session's teen", %{} do
      %{parent: parent, teen: teen} = linked_pair()
      session = log_session_with_notes(parent, teen)

      assert {:ok, attempt} =
               FocusQuiz.generate_from_session(session, &"http://example.com/#{&1.id}")

      assert attempt.mode == "focus"
      assert attempt.status == "assigned"
      assert attempt.user_id == teen.id
      assert attempt.drive_session_id == session.id
      assert attempt.question_count == 10
    end

    test "skips when there are no notes", %{} do
      %{parent: parent, teen: teen} = linked_pair()

      {:ok, session} =
        DrivingTime.create_manual_session(parent, teen, %{
          date: ~D[2026-11-30],
          duration_minutes: 30,
          kind: "day"
        })

      assert {:error, :no_notes} = FocusQuiz.generate_from_session(session, & &1)
    end

    test "skips when the teen already has a pending quiz", %{} do
      %{parent: parent, teen: teen} = linked_pair()
      session = log_session_with_notes(parent, teen)

      assert {:ok, _attempt} = FocusQuiz.generate_from_session(session, &"url/#{&1.id}")
      assert {:ok, :skipped} = FocusQuiz.generate_from_session(session, &"url/#{&1.id}")
    end
  end

  describe "pending_attempt/1" do
    test "returns nil when the teen has no focus quiz", %{} do
      assert FocusQuiz.pending_attempt(teen_fixture().id) == nil
    end
  end

  describe "unresolved_attempt/1" do
    test "returns the latest not-passed quiz", %{} do
      %{parent: parent, teen: teen} = linked_pair()
      session = log_session_with_notes(parent, teen)

      {:ok, attempt} = FocusQuiz.generate_from_session(session, &"url/#{&1.id}")
      assert %{id: id} = FocusQuiz.unresolved_attempt(teen.id)
      assert id == attempt.id
    end

    test "returns nil once the quiz is passed", %{} do
      %{parent: parent, teen: teen} = linked_pair()
      session = log_session_with_notes(parent, teen)

      {:ok, attempt} = FocusQuiz.generate_from_session(session, &"url/#{&1.id}")
      Repo.update!(Ecto.Changeset.change(attempt, status: "completed"))

      assert FocusQuiz.unresolved_attempt(teen.id) == nil
    end
  end

  describe "retake/1" do
    test "regenerates a fresh quiz for a failed attempt", %{} do
      %{parent: parent, teen: teen} = linked_pair()
      session = log_session_with_notes(parent, teen)

      {:ok, attempt} = FocusQuiz.generate_from_session(session, &"url/#{&1.id}")
      {:ok, failed} = attempt |> Ecto.Changeset.change(status: "failed") |> Repo.update()

      assert {:ok, retry} = FocusQuiz.retake(failed)
      assert %Attempt{} = retry
      assert retry.id != attempt.id
      assert retry.status == "assigned"
    end

    test "refuses to retake an attempt that was not failed", %{} do
      %{parent: parent, teen: teen} = linked_pair()
      session = log_session_with_notes(parent, teen)

      {:ok, attempt} = FocusQuiz.generate_from_session(session, &"url/#{&1.id}")

      assert {:error, :not_failed} = FocusQuiz.retake(attempt)
    end
  end
end
