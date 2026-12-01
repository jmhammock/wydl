defmodule Wydlm.FocusQuiz do
  @moduledoc """
  Generates focused practice quizzes from a parent's driving-session notes.

  A focus quiz is just a `Quiz.Attempt` with `mode: "focus"`, owned by a teen
  (`user_id`) and linked to the session whose notes generated it
  (`drive_session_id`), over a pre-chosen question set. There is no separate
  table: the attempt's question/answer/score machinery is reused as-is.
  """

  import Ecto.Query

  alias Wydlm.Accounts.{User, UserNotifier}
  alias Wydlm.DrivingTime.DriveSession
  alias Wydlm.Quiz
  alias Wydlm.Quiz.{Attempt, Bank, Question, Session}
  alias Wydlm.Repo

  @doc """
  Generates a focus quiz for `session`'s teen from its notes.

  The `url_fun` receives the created attempt and returns the URL emailed to the
  teen. Returns `{:ok, attempt}` on success, `{:ok, :skipped}` when the teen
  already has a pending quiz, or `{:error, reason}`.
  """
  def generate_from_session(%DriveSession{} = session, url_fun) do
    generate(session, url_fun, :deliver)
  end

  @doc """
  Regenerates a fresh quiz for a failed attempt's session, without re-emailing.
  """
  def retake(%Attempt{status: "failed"} = attempt) do
    case attempt.drive_session_id && Repo.get(DriveSession, attempt.drive_session_id) do
      nil -> {:error, :no_session}
      session -> generate(session, nil, :skip_deliver)
    end
  end

  def retake(%Attempt{}), do: {:error, :not_failed}

  defp generate(session, url_fun, deliver_email) do
    case session.notes do
      nil ->
        {:error, :no_notes}

      "" ->
        {:error, :no_notes}

      _notes ->
        if pending_attempt(session.teen_id) do
          {:ok, :skipped}
        else
          # Topic classification is not wired up yet: the quiz samples from the
          # whole bank. When a classifier lands, it will map `notes` to leaf
          # slugs and feed `sample_questions/1`.
          case sample_questions([]) do
            [] ->
              {:error, :no_questions}

            question_ids ->
              case Quiz.start_focus_attempt(session.teen_id, session.id, question_ids) do
                {:ok, %{attempt: attempt}} ->
                  if deliver_email == :deliver, do: deliver(session.teen_id, attempt, url_fun)
                  {:ok, attempt}

                {:error, :already_assigned} ->
                  {:ok, :skipped}

                {:error, reason} ->
                  {:error, reason}
              end
          end
        end
    end
  end

  @doc "The teen's pending focus quiz (assigned or in progress), if any."
  def pending_attempt(teen_id) do
    Repo.one(
      from a in Attempt,
        where:
          a.user_id == ^teen_id and a.mode == "focus" and a.status in ["assigned", "in_progress"],
        order_by: [desc: a.id],
        limit: 1
    )
  end

  @doc "The teen's latest focus quiz that hasn't been passed yet, if any."
  def unresolved_attempt(teen_id) do
    Repo.one(
      from a in Attempt,
        where: a.user_id == ^teen_id and a.mode == "focus" and a.status != "completed",
        order_by: [desc: a.id],
        limit: 1
    )
  end

  defp sample_questions(slugs) do
    count = Session.focus_question_count()

    case bank() do
      nil ->
        []

      bank ->
        focused_ids =
          case slugs do
            [] ->
              []

            slugs ->
              from(q in Question,
                join: s in assoc(q, :section),
                where: q.bank_id == ^bank.id and s.slug in ^slugs,
                select: q.id
              )
              |> Repo.all()
              |> Enum.shuffle()
          end

        chosen = Enum.take(focused_ids, count)

        if length(chosen) >= count do
          chosen
        else
          chosen ++ sample_rest(bank.id, focused_ids, count - length(chosen))
        end
    end
  end

  defp bank do
    Repo.one(from b in Bank, order_by: b.id, limit: 1)
  end

  defp sample_rest(bank_id, exclude_ids, needed) do
    base = from(q in Question, where: q.bank_id == ^bank_id)

    query =
      if exclude_ids == [] do
        base
      else
        from(q in base, where: q.id not in ^exclude_ids)
      end

    query
    |> select([q], q.id)
    |> Repo.all()
    |> Enum.shuffle()
    |> Enum.take(needed)
  end

  defp deliver(teen_id, attempt, url_fun) do
    case Repo.get(User, teen_id) do
      nil -> :ok
      teen -> UserNotifier.deliver_focus_quiz_available(teen, url_fun.(attempt))
    end
  end
end
