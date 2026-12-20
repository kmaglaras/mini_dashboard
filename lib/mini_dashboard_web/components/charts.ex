defmodule MiniDashboardWeb.Charts do
  @moduledoc """
  Small server-rendered charts (HTML + SVG, no JavaScript).

  Colours come from the `--color-chart-*` theme variables in `app.css`:
  `chart-1` (blue) is the single-series colour and "Survived",
  `chart-2` (orange) is "Died". Every value is also printed as text,
  so no chart relies on colour or hover alone.
  """
  use Phoenix.Component

  @doc """
  Vertical bar chart. Each bar is `%{label: String.t(), count: integer, tooltip: String.t()}`.

  An optional `band` (`%{from_pct: float, to_pct: float, label: String.t()}`)
  shades a horizontal range behind the bars, e.g. a normal reference range.
  """
  attr :id, :string, required: true
  attr :bars, :list, required: true
  attr :band, :map, default: nil

  def column_chart(assigns) do
    assigns = assign(assigns, :max, assigns.bars |> Enum.map(& &1.count) |> Enum.max(fn -> 0 end))

    ~H"""
    <div id={@id} class="w-full">
      <div class="relative h-52 border-b border-base-300">
        <div
          :if={@band}
          class="absolute inset-y-0 rounded-sm bg-success/10"
          style={"left: #{@band.from_pct}%; width: #{@band.to_pct - @band.from_pct}%"}
        >
          <span
            :if={@band.label}
            class="absolute left-1 top-1 text-[10px] font-medium text-base-content/60"
          >
            {@band.label}
          </span>
        </div>
        <div class="relative flex h-full items-end gap-0.5">
          <div
            :for={{bar, i} <- Enum.with_index(@bars)}
            id={"#{@id}-bar-#{i}"}
            class="group/bar relative flex h-full flex-1 flex-col items-center justify-end outline-none"
            tabindex="0"
          >
            <span class="mb-1 text-[11px] tabular-nums text-base-content/70">
              {if bar.count > 0, do: bar.count}
            </span>
            <div
              class="relative w-full max-w-12 rounded-t bg-chart-1 transition-opacity duration-150 group-hover/bar:opacity-80 group-focus/bar:opacity-80"
              style={"height: #{bar_pct(bar.count, @max)}%"}
            >
              <.tooltip>{bar.tooltip}</.tooltip>
            </div>
          </div>
        </div>
      </div>
      <div class="mt-1.5 flex gap-0.5">
        <span
          :for={bar <- @bars}
          class="flex-1 truncate text-center text-[10px] tabular-nums text-base-content/60"
        >
          {bar.label}
        </span>
      </div>
    </div>
    """
  end

  @doc """
  Horizontal bars, one row each: `%{label: String.t(), count: integer, pct: float}`.
  Bar length is the row's percentage of all patients.
  """
  attr :id, :string, required: true
  attr :rows, :list, required: true

  def bar_list(assigns) do
    ~H"""
    <ul id={@id} class="space-y-3">
      <li
        :for={{row, i} <- Enum.with_index(@rows)}
        id={"#{@id}-#{i}"}
        class="group/row grid grid-cols-[8.5rem_1fr_6.5rem] items-center gap-3 text-sm"
      >
        <span class="text-base-content/80">{row.label}</span>
        <div class="h-3 overflow-hidden rounded-full bg-base-200">
          <div
            class="h-full rounded-full bg-chart-1 transition-[width,opacity] duration-300 group-hover/row:opacity-80"
            style={"width: #{row.pct}%"}
          >
          </div>
        </div>
        <span class="text-right tabular-nums">
          <span class="font-medium">{format_number(row.pct, 1)}%</span>
          <span class="text-base-content/60">({row.count})</span>
        </span>
      </li>
    </ul>
    """
  end

  @doc """
  Two-part donut for survived vs died, with a legend that repeats the numbers.
  """
  attr :id, :string, required: true
  attr :outcome, :map, required: true

  def outcome_donut(assigns) do
    # The circle's circumference is 100, so dash lengths are percentages.
    # A small gap separates the two segments when both are present.
    gap = if assigns.outcome.died > 0 and assigns.outcome.survived > 0, do: 0.8, else: 0.0

    segments = [
      %{
        label: "Survived",
        count: assigns.outcome.survived,
        pct: assigns.outcome.survived_pct,
        class: "stroke-chart-1",
        key: "bg-chart-1",
        offset: 25.0
      },
      %{
        label: "Died",
        count: assigns.outcome.died,
        pct: assigns.outcome.died_pct,
        class: "stroke-chart-2",
        key: "bg-chart-2",
        offset: 25.0 - assigns.outcome.survived_pct
      }
    ]

    assigns = assign(assigns, segments: segments, gap: gap)

    ~H"""
    <div id={@id} class="flex flex-col items-center gap-6 sm:flex-row sm:gap-10">
      <svg viewBox="0 0 42 42" class="size-48 shrink-0" role="img" aria-label="Outcome split">
        <circle cx="21" cy="21" r="15.915" fill="none" class="stroke-base-200" stroke-width="6" />
        <circle
          :for={s <- @segments}
          :if={s.pct > 0}
          cx="21"
          cy="21"
          r="15.915"
          fill="none"
          class={[s.class, "transition-opacity duration-150 hover:opacity-80"]}
          stroke-width="6"
          stroke-dasharray={"#{max(s.pct - @gap, 0)} #{100 - max(s.pct - @gap, 0)}"}
          stroke-dashoffset={s.offset - @gap / 2}
        >
          <title>{s.label}: {s.count} patients ({format_number(s.pct, 1)}%)</title>
        </circle>
        <text
          x="21"
          y="20.5"
          text-anchor="middle"
          class="fill-base-content text-[7px] font-semibold"
        >
          {@outcome.total}
        </text>
        <text x="21" y="26" text-anchor="middle" class="fill-base-content/60 text-[3px]">
          patients
        </text>
      </svg>

      <ul class="space-y-4">
        <li :for={s <- @segments} class="flex items-start gap-3">
          <span class={["mt-1.5 size-3 shrink-0 rounded-sm", s.key]}></span>
          <div>
            <p class="text-sm text-base-content/70">{s.label}</p>
            <p class="text-2xl font-semibold tabular-nums tracking-tight">
              {s.count}
              <span class="text-base font-normal text-base-content/60">
                ({format_number(s.pct, 1)}%)
              </span>
            </p>
          </div>
        </li>
      </ul>
    </div>
    """
  end

  @doc """
  Compares one measure's mean between survivors and patients who died.
  `measure` is `%{label:, unit:, survived:, died:}`; means may be `nil`.
  """
  attr :id, :string, required: true
  attr :measure, :map, required: true

  def compare_card(assigns) do
    top = max(assigns.measure.survived || 0, assigns.measure.died || 0)

    rows = [
      %{label: "Survived", value: assigns.measure.survived, class: "bg-chart-1"},
      %{label: "Died", value: assigns.measure.died, class: "bg-chart-2"}
    ]

    assigns = assign(assigns, rows: rows, top: top)

    ~H"""
    <div
      id={@id}
      class="rounded-box border border-base-300 bg-base-100 p-4 transition-shadow duration-200 hover:shadow-md"
    >
      <p class="text-sm font-medium">{@measure.label}</p>
      <p class="text-xs text-base-content/60">mean, {@measure.unit}</p>
      <div class="mt-4 space-y-3">
        <div :for={row <- @rows}>
          <div class="flex items-baseline justify-between text-xs">
            <span class="text-base-content/60">{row.label}</span>
            <span class="text-sm font-semibold tabular-nums">
              {format_mean(row.value)}
            </span>
          </div>
          <div class="mt-1 h-2 overflow-hidden rounded-full bg-base-200">
            <div
              class={["h-full rounded-full transition-[width] duration-300", row.class]}
              style={"width: #{bar_pct(row.value || 0, @top)}%"}
            >
            </div>
          </div>
        </div>
      </div>
    </div>
    """
  end

  @doc "Colour key for the two outcome groups."
  def outcome_legend(assigns) do
    ~H"""
    <div class="flex items-center gap-4 text-xs text-base-content/70">
      <span class="inline-flex items-center gap-1.5">
        <span class="size-2.5 rounded-sm bg-chart-1"></span> Survived
      </span>
      <span class="inline-flex items-center gap-1.5">
        <span class="size-2.5 rounded-sm bg-chart-2"></span> Died
      </span>
    </div>
    """
  end

  slot :inner_block, required: true

  defp tooltip(assigns) do
    ~H"""
    <span class="pointer-events-none absolute bottom-full left-1/2 z-10 mb-6 -translate-x-1/2 whitespace-nowrap rounded-md bg-base-content px-2 py-1 text-xs text-base-100 opacity-0 shadow-sm transition-opacity duration-150 group-hover/bar:opacity-100 group-focus/bar:opacity-100">
      {render_slot(@inner_block)}
    </span>
    """
  end

  # Small means (e.g. creatinine ~1.2) need two decimals to show a difference.
  defp format_mean(nil), do: "—"
  defp format_mean(value) when abs(value) < 10, do: format_number(value * 1.0, 2)
  defp format_mean(value), do: format_number(value * 1.0, 1)

  defp bar_pct(_value, top) when top <= 0, do: 0
  defp bar_pct(value, top), do: Float.round(value / top * 100, 2)

  @doc """
  Integers print as-is; floats print with up to `decimals` places, trailing zeros dropped.
  """
  def format_number(value, decimals \\ 2)
  def format_number(nil, _decimals), do: "—"
  def format_number(value, _decimals) when is_integer(value), do: Integer.to_string(value)

  def format_number(value, decimals) when is_float(value) do
    value
    |> Float.round(decimals)
    |> :erlang.float_to_binary(decimals: decimals)
    |> String.trim_trailing("0")
    |> String.trim_trailing(".")
  end
end
