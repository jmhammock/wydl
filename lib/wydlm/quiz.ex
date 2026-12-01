defmodule Wydlm.Quiz do
  @moduledoc """
  Reads the question bank and manages anonymous attempts.
  """

  import Ecto.Query

  alias Wydlm.Quiz.{Attempt, AttemptAnswer, AttemptQuestion, Bank, Question}
  alias Wydlm.Repo

  @doc "The single question bank the app serves."
  def bank! do
    Repo.one!(from b in Bank, order_by: b.id, limit: 1)
  end

  @doc "How many questions the bank holds."
  def question_count(bank) do
    Repo.aggregate(Ecto.assoc(bank, :questions), :count)
  end

  @doc """
  Starts a run: picks `length` random questions and records the attempt.
  Returns the attempt with its questions preloaded in position order.
  """
  def start_attempt(bank, visitor_id, mode, length) do
    questions =
      from(q in Question,
        left_join: s in assoc(q, :section),
        where: q.bank_id == ^bank.id,
        select: %{id: q.id, section_id: q.section_id, section_title: s.title}
      )
      |> Repo.all()
      |> Enum.take_random(length)

    insert_run(
      %{
        visitor_id: visitor_id,
        bank_id: bank.id,
        mode: Atom.to_string(mode),
        question_count: length(questions),
        started_at: DateTime.utc_now()
      },
      questions
    )
  end

  @doc """
  Starts a focus quiz: an "assigned" run over a pre-chosen question set, owned
  by a teen and linked to the driving session whose notes generated it.
  """
  def start_focus_attempt(teen_id, drive_session_id, question_ids) do
    bank = bank!()

    questions =
      from(q in Question,
        left_join: s in assoc(q, :section),
        where: q.id in ^question_ids,
        select: %{id: q.id, section_id: q.section_id, section_title: s.title}
      )
      |> Repo.all()
      |> order_by_ids(question_ids)

    attempt_params = %{
      bank_id: bank.id,
      user_id: teen_id,
      drive_session_id: drive_session_id,
      mode: "focus",
      status: "assigned",
      question_count: length(questions)
    }

    try do
      insert_run(attempt_params, questions)
    rescue
      # The one-pending-per-teen partial unique index fired: another quiz for
      # this teen is already assigned.
      Ecto.ConstraintError -> {:error, :already_assigned}
    end
  end

  defp insert_run(attempt_params, questions) do
    now = DateTime.utc_now()

    result =
      Repo.transaction(fn ->
        attempt =
          %Attempt{}
          |> struct(attempt_params)
          |> Repo.insert!()

        entries =
          questions
          |> Enum.with_index()
          |> Enum.map(fn {%{
                            id: question_id,
                            section_id: section_id,
                            section_title: section_title
                          }, position} ->
            %{
              attempt_id: attempt.id,
              question_id: question_id,
              section_id: section_id,
              section_title: section_title,
              position: position,
              inserted_at: now,
              updated_at: now
            }
          end)

        Repo.insert_all(AttemptQuestion, entries)

        attempt
      end)

    case result do
      {:ok, attempt} -> {:ok, %{attempt: attempt, questions: load_questions(attempt)}}
      {:error, _} = error -> error
    end
  end

  defp order_by_ids(questions, ids) do
    by_id = Map.new(questions, &{&1.id, &1})
    Enum.map(ids, &Map.fetch!(by_id, &1))
  end

  @doc "Fetches a single attempt by id."
  def get_attempt(id), do: Repo.get(Attempt, id)

  @doc """
  Marks an assigned focus quiz as started, recording its start time.

  Already-started attempts are returned unchanged.
  """
  def mark_focus_started(%Attempt{status: "assigned"} = attempt) do
    attempt
    |> Ecto.Changeset.change(status: "in_progress", started_at: DateTime.utc_now())
    |> Repo.update()
  end

  def mark_focus_started(attempt), do: {:ok, attempt}

  @doc "Records a committed answer against an attempt question."
  def record_answer(attempt_question, chosen_option) do
    Repo.insert(%AttemptAnswer{
      attempt_question_id: attempt_question.id,
      chosen_option_id: chosen_option.id,
      correct: chosen_option.correct,
      answered_at: DateTime.utc_now()
    })
  end

  @doc "Marks an attempt completed or failed, recording its score and end time."
  def finish_attempt(attempt, status) do
    correct_count = Enum.count(load_answers(attempt), & &1.correct)

    attempt
    |> Ecto.Changeset.change(
      status: Atom.to_string(status),
      correct_count: correct_count,
      finished_at: DateTime.utc_now()
    )
    |> Repo.update()
  end

  @doc "Marks an attempt abandoned, recording its end time."
  def abandon_attempt(attempt) do
    attempt
    |> Ecto.Changeset.change(status: "abandoned", finished_at: DateTime.utc_now())
    |> Repo.update()
  end

  @doc "The most recent finished attempts for a visitor, newest first."
  def recent_attempts(visitor_id, limit \\ 5) do
    Repo.all(
      from a in Attempt,
        where: a.visitor_id == ^visitor_id and a.status in ["completed", "failed"],
        order_by: [desc: a.finished_at],
        limit: ^limit
    )
  end

  @doc "The attempt questions for an attempt, in position order, with options loaded."
  def load_questions(attempt) do
    Repo.all(
      from aq in AttemptQuestion,
        where: aq.attempt_id == ^attempt.id,
        order_by: aq.position,
        preload: [question: [:answer_options, :section]]
    )
    |> Enum.map(fn aq -> %{aq | question: sort_options(aq.question)} end)
  end

  @doc "The committed answers for an attempt, in question order."
  def load_answers(attempt) do
    Repo.all(
      from a in AttemptAnswer,
        join: aq in AttemptQuestion,
        on: aq.id == a.attempt_question_id,
        where: aq.attempt_id == ^attempt.id,
        order_by: aq.position
    )
  end

  defp sort_options(%{answer_options: options} = question) do
    %{question | answer_options: Enum.sort_by(options, & &1.position)}
  end
end
