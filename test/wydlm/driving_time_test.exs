defmodule Wydlm.DrivingTimeTest do
  use Wydlm.DataCase

  alias Wydlm.DrivingTime
  alias Wydlm.DrivingTime.DriveSession

  import Wydlm.AccountsFixtures

  describe "create_manual_session/3" do
    setup do
      parent = parent_fixture()
      teen = teen_fixture()
      family_link_fixture(parent, teen)
      %{parent: parent, teen: teen}
    end

    test "logs a session for a linked teen", %{parent: parent, teen: teen} do
      attrs = %{date: ~D[2026-11-23], duration_minutes: 45, kind: "day"}

      assert {:ok, %DriveSession{status: "finalized", duration_minutes: 45}} =
               DrivingTime.create_manual_session(parent, teen, attrs)
    end

    test "requires duration", %{parent: parent, teen: teen} do
      {:error, changeset} =
        DrivingTime.create_manual_session(parent, teen, %{date: ~D[2026-11-23]})

      assert %{duration_minutes: ["can't be blank"]} = errors_on(changeset)
    end

    test "refuses a future date", %{parent: parent, teen: teen} do
      {:error, changeset} =
        DrivingTime.create_manual_session(parent, teen, %{
          date: ~D[2099-01-01],
          duration_minutes: 45
        })

      assert %{date: ["can't be in the future"]} = errors_on(changeset)
    end

    test "refuses when not linked", %{teen: teen} do
      other_parent = parent_fixture()

      assert {:error, :not_linked} =
               DrivingTime.create_manual_session(other_parent, teen, %{
                 date: ~D[2026-11-23],
                 duration_minutes: 45
               })
    end

    test "refuses when the caller is not a parent", %{teen: teen} do
      assert {:error, :not_a_parent} =
               DrivingTime.create_manual_session(teen, teen, %{
                 date: ~D[2026-11-23],
                 duration_minutes: 45
               })
    end
  end

  describe "timer lifecycle" do
    setup do
      parent = parent_fixture()
      teen = teen_fixture()
      family_link_fixture(parent, teen)
      %{parent: parent, teen: teen}
    end

    test "starts, stops, and finalizes a session", %{parent: parent, teen: teen} do
      assert {:ok, %DriveSession{status: "in_progress", started_at: started_at}} =
               DrivingTime.start_timer(parent, teen, "day")

      assert started_at != nil

      {:ok, session} = DrivingTime.stop_timer(DrivingTime.active_timer(parent))
      assert session.status == "stopped"
      assert session.ended_at != nil

      assert {:ok, %DriveSession{status: "finalized"}} = DrivingTime.finalize(session, "a note")

      assert [%DriveSession{notes: "a note"}] = DrivingTime.list_sessions(teen)
    end

    test "only allows one pending timer per parent", %{parent: parent, teen: teen} do
      assert {:ok, _} = DrivingTime.start_timer(parent, teen, "day")
      assert {:error, :timer_already_running} = DrivingTime.start_timer(parent, teen, "night")
    end

    test "discard deletes a pending session", %{parent: parent, teen: teen} do
      {:ok, session} = DrivingTime.start_timer(parent, teen, "day")
      assert {:ok, _} = DrivingTime.discard(session)
      assert DrivingTime.active_timer(parent) == nil
    end

    test "finalize computes duration from start and end", %{parent: parent, teen: teen} do
      {:ok, session} = DrivingTime.start_timer(parent, teen, "day")

      session = %{
        session
        | started_at: ~U[2026-11-23 10:00:00Z],
          ended_at: ~U[2026-11-23 11:15:00Z]
      }

      assert {:ok, %DriveSession{duration_minutes: 75, date: ~D[2026-11-23]}} =
               DrivingTime.finalize(session, nil)
    end
  end

  describe "totals/1" do
    test "sums total and night minutes" do
      parent = parent_fixture()
      teen = teen_fixture()
      family_link_fixture(parent, teen)

      DrivingTime.create_manual_session(parent, teen, %{
        date: ~D[2026-11-20],
        duration_minutes: 60,
        kind: "day"
      })

      DrivingTime.create_manual_session(parent, teen, %{
        date: ~D[2026-11-21],
        duration_minutes: 30,
        kind: "night"
      })

      DrivingTime.create_manual_session(parent, teen, %{
        date: ~D[2026-11-22],
        duration_minutes: 15,
        kind: "night"
      })

      assert %{total_minutes: 105, night_minutes: 45} = DrivingTime.totals(teen)
    end

    test "excludes pending sessions from totals" do
      parent = parent_fixture()
      teen = teen_fixture()
      family_link_fixture(parent, teen)

      {:ok, _} = DrivingTime.start_timer(parent, teen, "day")

      assert %{total_minutes: 0, night_minutes: 0} = DrivingTime.totals(teen)
    end
  end
end
