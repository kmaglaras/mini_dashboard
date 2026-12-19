defmodule MiniDashboard.Patients.Analysis do
  @moduledoc """
  Filtering and aggregate numbers behind the dashboard tabs.
  """

  @lab_parameters [
    {:ejection_fraction, "Ejection fraction", "%", 50, 70},
    {:creatinine_phosphokinase, "Creatinine phosphokinase (CPK)", "mcg/L", 10, 120},
    {:platelets, "Platelets", "k/mL", 150, 450},
    {:serum_creatinine, "Serum creatinine", "mg/dL", 0.6, 1.3},
    {:serum_sodium, "Serum sodium", "mEq/L", 135, 145}
  ]

  @risk_factors [
    {:anaemia, "Anaemia"},
    {:diabetes, "Diabetes"},
    {:high_blood_pressure, "High blood pressure"},
    {:smoking, "Smoking"}
  ]

  @outcome_measures [
    {:time, "Follow-up", "days"},
    {:age, "Age", "years"},
    {:ejection_fraction, "Ejection fraction", "%"},
    {:serum_creatinine, "Serum creatinine", "mg/dL"},
    {:serum_sodium, "Serum sodium", "mEq/L"}
  ]

  @doc """
  Keeps records matching `sex` (`:all`, `:male` or `:female`) whose age is
  within `min_age..max_age`, inclusive.
  """
  def filter(records, sex, min_age, max_age) do
    Enum.filter(records, fn r ->
      (sex == :all or r.sex == sex) and r.age >= min_age and r.age <= max_age
    end)
  end

  @doc "The lowest and highest age in `records`, rounded outward to whole years."
  def age_bounds([]), do: {0, 0}

  def age_bounds(records) do
    {min, max} = records |> Enum.map(& &1.age) |> Enum.min_max()
    {floor(min), ceil(max)}
  end

  ## Tab 1: overview & risk factors

  @doc "Patient counts per 5-year age band, from the youngest to the oldest band."
  def age_histogram(records, {min_age, max_age}) do
    first = div(min_age, 5) * 5
    last = div(max_age, 5) * 5

    counts = Enum.frequencies_by(records, &(div(floor(&1.age), 5) * 5))

    for start <- first..last//5 do
      %{label: "#{start}–#{start + 4}", count: Map.get(counts, start, 0)}
    end
  end

  @doc "Count and share of male and female patients."
  def sex_split(records) do
    total = length(records)

    for {sex, label} <- [male: "Male", female: "Female"] do
      count = Enum.count(records, &(&1.sex == sex))
      %{label: label, count: count, pct: pct(count, total)}
    end
  end

  @doc "Count and share of patients with each risk factor."
  def risk_factors(records) do
    total = length(records)

    for {field, label} <- @risk_factors do
      count = Enum.count(records, &Map.fetch!(&1, field))
      %{label: label, count: count, pct: pct(count, total)}
    end
  end

  ## Tab 2: clinical & laboratory assessment

  @doc "The lab parameters as `{label, field_name}` pairs, for a select input."
  def lab_parameter_options do
    for {field, label, _unit, _low, _high} <- @lab_parameters, do: {label, Atom.to_string(field)}
  end

  @doc "Looks up a lab parameter by its field name; falls back to the first one."
  def lab_parameter(name) do
    Enum.find(@lab_parameters, hd(@lab_parameters), fn {field, _, _, _, _} ->
      Atom.to_string(field) == name
    end)
    |> then(fn {field, label, unit, low, high} ->
      %{field: field, label: label, unit: unit, low: low, high: high}
    end)
  end

  @doc """
  Summary statistics, normal-range counts and a 10-bin histogram for one lab
  parameter. `all_records` fixes the histogram's bins, so they stay the same
  while filters change.
  """
  def lab_stats(records, all_records, parameter) do
    values = Enum.map(records, &lab_value(&1, parameter.field))
    all_values = Enum.map(all_records, &lab_value(&1, parameter.field))
    total = length(values)

    below = Enum.count(values, &(&1 < parameter.low))
    above = Enum.count(values, &(&1 > parameter.high))
    normal = total - below - above

    %{
      count: total,
      mean: mean(values),
      median: median(values),
      min: if(values == [], do: nil, else: Enum.min(values)),
      max: if(values == [], do: nil, else: Enum.max(values)),
      ranges: [
        %{label: "Below normal", count: below, pct: pct(below, total)},
        %{label: "Normal", count: normal, pct: pct(normal, total)},
        %{label: "Above normal", count: above, pct: pct(above, total)}
      ],
      histogram: histogram(values, all_values, 10),
      scale: Enum.min_max(all_values, fn -> {0, 1} end)
    }
  end

  # Platelets are stored per mL; show them in thousands per mL.
  defp lab_value(record, :platelets), do: record.platelets / 1000
  defp lab_value(record, field), do: Map.fetch!(record, field)

  defp histogram(values, all_values, bins) do
    {lo, hi} = Enum.min_max(all_values, fn -> {0, 1} end)
    width = max((hi - lo) / bins, 1.0e-9)

    counts =
      Enum.frequencies_by(values, fn v -> min(trunc((v - lo) / width), bins - 1) end)

    for i <- 0..(bins - 1) do
      %{from: lo + i * width, to: lo + (i + 1) * width, count: Map.get(counts, i, 0)}
    end
  end

  ## Tab 3: clinical outcome

  @doc "How many patients died during follow-up and how many survived."
  def outcome_split(records) do
    total = length(records)
    died = Enum.count(records, & &1.death_event)
    survived = total - died

    %{
      total: total,
      died: died,
      survived: survived,
      died_pct: pct(died, total),
      survived_pct: pct(survived, total)
    }
  end

  @doc "Mean of each outcome measure for survivors and for patients who died."
  def outcome_comparison(records) do
    {died, survived} = Enum.split_with(records, & &1.death_event)

    for {field, label, unit} <- @outcome_measures do
      %{
        field: field,
        label: label,
        unit: unit,
        survived: mean(Enum.map(survived, &Map.fetch!(&1, field))),
        died: mean(Enum.map(died, &Map.fetch!(&1, field)))
      }
    end
  end

  ## Helpers

  defp pct(_count, 0), do: 0.0
  defp pct(count, total), do: count / total * 100

  defp mean([]), do: nil
  defp mean(values), do: Enum.sum(values) / length(values)

  defp median([]), do: nil

  defp median(values) do
    sorted = Enum.sort(values)
    middle = div(length(sorted), 2)

    if rem(length(sorted), 2) == 1 do
      Enum.at(sorted, middle)
    else
      (Enum.at(sorted, middle - 1) + Enum.at(sorted, middle)) / 2
    end
  end
end
