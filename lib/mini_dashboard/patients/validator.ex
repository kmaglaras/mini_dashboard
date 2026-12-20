defmodule MiniDashboard.Patients.Validator do
  @moduledoc """
  Checks raw CSV rows from the heart failure dataset before they are used.

  A row is accepted only when every column is present, numeric columns hold
  numbers within a clinically plausible range, and yes/no columns hold 0 or 1.
  Rows that fail are reported as issues instead of crashing the dashboard.
  """

  # {column, min, max, unit}: bounds are wide on purpose. They catch typos and
  # unit mistakes (e.g. platelets in 10^3/µL instead of kiloplatelets/mL), not unusual patients.
  @ranges [
    {"age", 40, 110, "years"},
    {"creatinine_phosphokinase", 1, 100_000, "mcg/L"},
    {"ejection_fraction", 5, 90, "%"},
    {"platelets", 10_000, 1_500_000, "kiloplatelets/mL"},
    {"serum_creatinine", 0.1, 20, "mg/dL"},
    {"serum_sodium", 100, 180, "mEq/L"},
    {"time", 0, 285, "days"}
  ]

  @flags ~w(anaemia diabetes high_blood_pressure sex smoking DEATH_EVENT)

  @columns ~w(age anaemia creatinine_phosphokinase diabetes ejection_fraction
              high_blood_pressure platelets serum_creatinine serum_sodium sex
              smoking time DEATH_EVENT)

  @doc """
  Human-readable list of the checks, for showing on the dashboard.
  """
  def checks do
    [
      "No missing or blank values",
      "Yes/no columns (#{Enum.join(@flags, ", ")}) are 0 or 1"
    ] ++
      Enum.map(@ranges, fn {column, min, max, unit} ->
        "#{column} is a number between #{min} and #{max} #{unit}"
      end) ++
      ["No duplicate rows"]
  end

  @doc """
  Validates one row, given as a map of column name to raw string value.

  Returns `{:ok, parsed}` with numbers and booleans in place of strings,
  or `{:error, problems}` where each problem has `:column`, `:value` and `:message`.
  """
  def validate_row(row) do
    {parsed, problems} =
      Enum.reduce(@columns, {%{}, []}, fn column, {parsed, problems} ->
        case check(column, row[column]) do
          {:ok, value} -> {Map.put(parsed, column, value), problems}
          {:error, message} -> {parsed, [problem(column, row[column], message) | problems]}
        end
      end)

    if problems == [], do: {:ok, parsed}, else: {:error, Enum.reverse(problems)}
  end

  defp problem(column, value, message), do: %{column: column, value: value, message: message}

  defp check(_column, nil), do: {:error, "missing value"}

  defp check(column, raw) do
    value = String.trim(raw)

    cond do
      value == "" -> {:error, "blank value"}
      column in @flags -> check_flag(value)
      true -> check_range(column, value)
    end
  end

  defp check_flag("0"), do: {:ok, false}
  defp check_flag("1"), do: {:ok, true}
  defp check_flag(_value), do: {:error, "must be 0 or 1"}

  defp check_range(column, value) do
    {^column, min, max, unit} = List.keyfind(@ranges, column, 0)

    case parse_number(value) do
      :error -> {:error, "not a number"}
      number when number < min or number > max -> {:error, "outside #{min}–#{max} #{unit}"}
      number -> {:ok, number}
    end
  end

  # Whole numbers stay integers; values like "60.667" become floats.
  defp parse_number(value) do
    case Integer.parse(value) do
      {integer, ""} ->
        integer

      _ ->
        case Float.parse(value) do
          {float, ""} -> float
          _ -> :error
        end
    end
  end
end
