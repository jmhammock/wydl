defmodule WydlmWeb.FocusQuizLive do
  use WydlmWeb, :live_view

  import WydlmWeb.QuizComponents

  alias Wydlm.FocusQuiz
  alias Wydlm.Quiz
  alias Wydlm.Quiz.Session

  @impl true
  def mount(%{"id" => id}, _session, socket) do
    user = socket.assigns.current_scope.user
    attempt = attempt_for(id)

    cond do
      not authorized?(attempt, user) ->
        {:ok, redirect(socket, to: ~p"/drive/log")}

      attempt.status in ["completed", "failed"] ->
        {:ok, assign_result(socket, attempt)}

      true ->
        {:ok, attempt} = Quiz.mark_focus_started(attempt)

        {:ok,
         socket
         |> assign(:attempt, attempt)
         |> assign(:questions, Quiz.load_questions(attempt))
         |> assign(:answers, Quiz.load_answers(attempt))
         |> assign(:phase, :question)
         |> assign(:chosen, nil)}
    end
  end

  @impl true
  def handle_event("choose", %{"option-id" => id}, socket) do
    with nil <- socket.assigns.chosen,
         {option_id, ""} <- Integer.parse(id),
         %{question: question} <- current_question(socket.assigns),
         true <- Enum.any?(question.answer_options, &(&1.id == option_id)) do
      {:noreply, assign(socket, :chosen, option_id)}
    else
      _ -> {:noreply, socket}
    end
  end

  def handle_event("next", _params, socket) do
    case {socket.assigns.chosen, current_question(socket.assigns)} do
      {chosen_id, attempt_question} when is_integer(chosen_id) ->
        case Enum.find(attempt_question.question.answer_options, &(&1.id == chosen_id)) do
          nil ->
            {:noreply, socket}

          chosen_option ->
            {:ok, answer} = Quiz.record_answer(attempt_question, chosen_option)
            answers = socket.assigns.answers ++ [answer]
            socket = assign(socket, answers: answers, chosen: nil)

            if length(answers) == length(socket.assigns.questions) do
              status = if Session.passed?(:focus, answers), do: :completed, else: :failed
              {:ok, _attempt} = Quiz.finish_attempt(socket.assigns.attempt, status)
              {:noreply, assign(socket, phase: :results)}
            else
              {:noreply, socket}
            end
        end

      _ ->
        {:noreply, socket}
    end
  end

  def handle_event("retry", _params, socket) do
    case FocusQuiz.retake(socket.assigns.attempt) do
      {:ok, attempt} ->
        {:noreply, push_navigate(socket, to: ~p"/focus-quiz/#{attempt.id}")}

      _ ->
        {:noreply, put_flash(socket, :error, "Couldn't create a new quiz.")}
    end
  end

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_scope={@current_scope}>
      <div class="space-y-6">
        <div>
          <.header>
            Focus quiz
            <:subtitle>Practice the areas from your last drive.</:subtitle>
          </.header>
        </div>

        <%= if @phase == :results do %>
          <.results answers={@answers} questions={@questions} />
        <% else %>
          <.question_screen
            question={current_question(assigns)}
            answers_count={length(@answers)}
            total={length(@questions)}
            chosen={@chosen}
          />
        <% end %>
      </div>
    </Layouts.app>
    """
  end

  defp question_screen(assigns) do
    ~H"""
    <div>
      <div class="mb-3">
        <p class="mb-1 text-sm text-neutral">
          Question {@answers_count + 1} of {@total}
        </p>
        <progress
          class="progress progress-primary w-full"
          value={@answers_count + 1}
          max={@total}
        ></progress>
      </div>

      <div class="card card-border bg-base-100">
        <div class="card-body">
          <p class="mb-2 text-xs font-semibold uppercase tracking-wider text-neutral">
            {@question.question.section.title}
          </p>
          <h1 class="mb-4 text-xl leading-snug">{@question.question.prompt}</h1>

          <div class="grid gap-2">
            <.option_button
              :for={option <- @question.question.answer_options}
              option={option}
              chosen={@chosen}
              letter={letter(option.position)}
            />
          </div>

          <.feedback
            :if={@chosen}
            question={@question.question}
            chosen={@chosen}
            last={@answers_count + 1 == @total}
          />
        </div>
      </div>
    </div>
    """
  end

  defp results(assigns) do
    assigns =
      assigns
      |> assign(:passed, Session.passed?(:focus, assigns.answers))
      |> assign(:missed, missed(assigns.answers))

    ~H"""
    <div class="space-y-4">
      <div class="card card-border bg-base-100">
        <div class="card-body">
          <h1 class={["card-title", if(@passed, do: "text-success", else: "text-error")]}>
            {if @passed, do: "Passed", else: "Not passed"}
          </h1>
          <p class="text-5xl font-bold leading-none">
            {Session.correct_count(@answers)} / {Session.focus_question_count()}
          </p>
          <p class="text-neutral">{focus_result_text(@answers)}</p>
          <div class="mt-2">
            <button :if={!@passed} type="button" class="btn btn-primary btn-block" phx-click="retry">
              Try again
            </button>
            <.link navigate={~p"/drive/log"} class="btn btn-block btn-soft">
              Back to driving log
            </.link>
          </div>
        </div>
      </div>

      <section :if={@missed != []}>
        <h2 class="mb-3 text-lg font-semibold">Review — {length(@missed)} missed</h2>
        <div class="space-y-2">
          <.missed_item
            :for={{answer, index} <- @missed}
            answer={answer}
            question={Enum.at(@questions, index)}
          />
        </div>
      </section>
    </div>
    """
  end

  defp authorized?(%{mode: "focus", user_id: user_id}, %{id: user_id}), do: true
  defp authorized?(_, _), do: false

  defp attempt_for(id) do
    case Integer.parse(id) do
      {attempt_id, ""} -> Quiz.get_attempt(attempt_id)
      _ -> nil
    end
  end

  defp missed(answers) do
    answers
    |> Enum.with_index()
    |> Enum.filter(fn {answer, _index} -> not answer.correct end)
  end

  defp assign_result(socket, attempt) do
    socket
    |> assign(:attempt, attempt)
    |> assign(:questions, Quiz.load_questions(attempt))
    |> assign(:answers, Quiz.load_answers(attempt))
    |> assign(:phase, :results)
    |> assign(:chosen, nil)
  end

  defp current_question(assigns) do
    Enum.at(assigns.questions, length(assigns.answers))
  end

  defp focus_result_text(answers) do
    correct = Session.correct_count(answers)

    if Session.passed?(:focus, answers) do
      "#{correct} of #{Session.focus_question_count()} correct. Nice work!"
    else
      "You need #{Session.focus_pass_mark()} of #{Session.focus_question_count()} to pass."
    end
  end
end
