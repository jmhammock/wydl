defmodule WydlmWeb.QuizComponents do
  @moduledoc """
  Shared question/answer rendering used by both the public practice quiz and
  the authenticated focus quiz.
  """

  use WydlmWeb, :html

  attr :option, :map, required: true
  attr :chosen, :any, required: true
  attr :letter, :string, required: true

  def option_button(assigns) do
    assigns = assign(assigns, :revealed, assigns.chosen != nil)

    ~H"""
    <button
      type="button"
      disabled={@revealed}
      class={[
        "flex w-full items-start gap-3 rounded-lg border border-base-300 bg-base-100 px-3 py-3 text-left transition-colors",
        if(@revealed, do: "cursor-default", else: "hover:border-primary"),
        option_state_class(@option, @chosen, @revealed)
      ]}
      phx-click="choose"
      phx-value-option-id={@option.id}
    >
      <span class="flex-none font-bold text-neutral" aria-hidden="true">{@letter}</span>
      <span>{@option.text}</span>
    </button>
    """
  end

  attr :question, :map, required: true
  attr :chosen, :any, required: true
  attr :last, :boolean, required: true

  def feedback(assigns) do
    chosen_option = Enum.find(assigns.question.answer_options, &(&1.id == assigns.chosen))
    assigns = assign(assigns, :correct, chosen_option.correct)

    ~H"""
    <div class="mt-5 border-t border-base-300 pt-4">
      <p class={["mb-2 font-bold", if(@correct, do: "text-success", else: "text-error")]}>
        {if @correct, do: "Correct.", else: "Not quite."}
      </p>
      <p :if={!@correct} class="mb-2">
        <strong>Correct answer: </strong>
        {correct_answer(@question)}
      </p>
      <p class="mb-4 text-[0.95rem] text-neutral">{@question.explanation}</p>
      <button type="button" class="btn btn-primary btn-block" phx-click="next">
        {if @last, do: "See results", else: "Next"}
      </button>
    </div>
    """
  end

  def option_state_class(option, chosen, revealed) do
    cond do
      not revealed -> ""
      option.correct -> "option-right"
      option.id == chosen -> "option-wrong"
      true -> "opacity-50"
    end
  end

  def correct_answer(question) do
    case Enum.find(question.answer_options, & &1.correct) do
      nil -> ""
      option -> option.text
    end
  end

  def chosen_answer(question, chosen_option_id) do
    case Enum.find(question.answer_options, &(&1.id == chosen_option_id)) do
      nil -> ""
      option -> option.text
    end
  end

  attr :question, :map, required: true
  attr :answer, :map, required: true

  def missed_item(assigns) do
    ~H"""
    <details class="card card-border bg-base-100">
      <summary class="card-body py-3 font-semibold cursor-pointer">
        {@question.question.prompt}
      </summary>
      <div class="card-body pt-0">
        <p class="text-xs font-semibold uppercase tracking-wider text-neutral">
          {@question.question.section.title}
        </p>
        <p>
          <strong>Correct answer: </strong>
          {correct_answer(@question.question)}
        </p>
        <p>You chose: {chosen_answer(@question.question, @answer.chosen_option_id)}</p>
        <p class="text-[0.95rem] text-neutral">{@question.question.explanation}</p>
      </div>
    </details>
    """
  end

  def letter(position), do: Enum.at(~w(A B C D E F), position, "?")
end
