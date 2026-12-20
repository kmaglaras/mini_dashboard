defmodule MiniDashboard.Patients do
  @moduledoc """
  Loads and validates the heart failure clinical records from `priv/data/dataset.csv`.
  """

  alias MiniDashboard.Patients.{Record, Validator}

  @doc """
  Reads the dataset, validates every row and returns the valid records
  together with a validation report.

  Rows that fail validation are left out of `:records` and described in
  `report.issues`, one issue per problem. Each issue's `:line` is the line
  number in the CSV file (the header is line 1).
  """
  def load(path \\ dataset_path()) do
    case read_rows(path) do
      {:ok, header, rows} -> validate(header, rows)
      {:error, message} -> failed_report(message)
    end
  end

  @doc """
  Headline numbers for a list of records.
  """
  def summary(records) do
    total = length(records)
    deaths = Enum.count(records, & &1.death_event)

    %{
      patients: total,
      deaths: deaths,
      mortality_pct: if(total > 0, do: deaths / total * 100, else: 0.0),
      median_age: median(Enum.map(records, & &1.age)),
      median_ejection_fraction: median(Enum.map(records, & &1.ejection_fraction)),
      follow_up_range: Enum.min_max(Enum.map(records, & &1.time), fn -> {0, 0} end)
    }
  end

  @doc "Where the dataset CSV file lives."
  def dataset_path, do: Application.app_dir(:mini_dashboard, "priv/data/dataset.csv")

  defp read_rows(path) do
    if File.exists?(path) do
      path
      |> File.stream!()
      |> CSV.decode()
      |> Enum.to_list()
      |> case do
        [] -> {:error, "The dataset file is empty."}
        [{:ok, header} | rows] -> {:ok, header, rows}
        [{:error, message} | _] -> {:error, "Could not read the header: #{message}"}
      end
    else
      {:error, "The dataset file was not found."}
    end
  end

  defp validate(header, rows) do
    header = Enum.map(header, &String.trim/1)

    {records, issues, _seen} =
      rows
      |> Enum.with_index(2)
      |> Enum.reduce({[], [], MapSet.new()}, fn {row, line}, acc ->
        check_row(row, line, header, acc)
      end)

    records = Enum.reverse(records)
    issues = issues |> Enum.reverse() |> number_issues()

    {records, report(length(rows), records, issues)}
  end

  defp check_row({:error, message}, line, _header, {records, issues, seen}) do
    {records, [issue(line, nil, nil, message) | issues], seen}
  end

  defp check_row({:ok, values}, line, header, {records, issues, seen}) do
    cond do
      length(values) != length(header) ->
        message = "has #{length(values)} values, expected #{length(header)}"
        {records, [issue(line, nil, nil, message) | issues], seen}

      MapSet.member?(seen, values) ->
        {records, [issue(line, nil, nil, "duplicate of an earlier row") | issues], seen}

      true ->
        row = header |> Enum.zip(values) |> Map.new()

        case Validator.validate_row(row) do
          {:ok, parsed} ->
            record = to_record(parsed)
            {[record | records], issues, MapSet.put(seen, values)}

          {:error, problems} ->
            new_issues = Enum.map(problems, &issue(line, &1.column, &1.value, &1.message))
            {records, Enum.reverse(new_issues) ++ issues, MapSet.put(seen, values)}
        end
    end
  end

  defp issue(line, column, value, message),
    do: %{line: line, column: column, value: value, message: message}

  defp number_issues(issues) do
    issues
    |> Enum.with_index(1)
    |> Enum.map(fn {issue, n} -> Map.put(issue, :id, "issue-#{n}") end)
  end

  defp report(rows_read, records, issues) do
    %{
      rows_read: rows_read,
      rows_valid: length(records),
      rows_rejected: rows_read - length(records),
      issues: issues,
      error: nil,
      checks: Validator.checks()
    }
  end

  defp failed_report(message) do
    {[],
     %{
       rows_read: 0,
       rows_valid: 0,
       rows_rejected: 0,
       issues: [],
       error: message,
       checks: Validator.checks()
     }}
  end

  defp to_record(row) do
    %Record{
      id: random_id(),
      age: row["age"],
      anaemia: row["anaemia"],
      creatinine_phosphokinase: row["creatinine_phosphokinase"],
      diabetes: row["diabetes"],
      ejection_fraction: row["ejection_fraction"],
      high_blood_pressure: row["high_blood_pressure"],
      platelets: row["platelets"],
      serum_creatinine: row["serum_creatinine"],
      serum_sodium: row["serum_sodium"],
      sex: if(row["sex"], do: :male, else: :female),
      smoking: row["smoking"],
      time: row["time"],
      death_event: row["DEATH_EVENT"]
    }
  end

  # A random key that only tells rows apart, so a record can't be traced
  # back to its position in the source file.
  defp random_id, do: :crypto.strong_rand_bytes(8) |> Base.encode16(case: :lower)

  defp median([]), do: nil

  defp median(values) do
    sorted = Enum.sort(values)
    count = length(sorted)
    middle = div(count, 2)

    if rem(count, 2) == 1 do
      Enum.at(sorted, middle)
    else
      (Enum.at(sorted, middle - 1) + Enum.at(sorted, middle)) / 2
    end
  end
end
