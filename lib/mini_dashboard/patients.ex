defmodule MiniDashboard.Patients do
  @moduledoc """
  Loads the heart failure clinical records from `priv/data/dataset.csv`.
  """

  alias MiniDashboard.Patients.Record

  @doc """
  Returns every patient record from the dataset, in file order.
  """
  def list_records do
    dataset_path()
    |> File.stream!()
    |> CSV.decode!(headers: true)
    |> Stream.with_index(1)
    |> Enum.map(fn {row, id} -> to_record(row, id) end)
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

  defp dataset_path, do: Application.app_dir(:mini_dashboard, "priv/data/dataset.csv")

  defp to_record(row, id) do
    %Record{
      id: id,
      age: number(row["age"]),
      anaemia: flag(row["anaemia"]),
      creatinine_phosphokinase: number(row["creatinine_phosphokinase"]),
      diabetes: flag(row["diabetes"]),
      ejection_fraction: number(row["ejection_fraction"]),
      high_blood_pressure: flag(row["high_blood_pressure"]),
      platelets: number(row["platelets"]),
      serum_creatinine: number(row["serum_creatinine"]),
      serum_sodium: number(row["serum_sodium"]),
      sex: if(row["sex"] == "1", do: :male, else: :female),
      smoking: flag(row["smoking"]),
      time: number(row["time"]),
      death_event: flag(row["DEATH_EVENT"])
    }
  end

  defp flag("1"), do: true
  defp flag("0"), do: false

  # Whole numbers stay integers; values like "60.667" become floats.
  defp number(value) do
    if String.contains?(value, ".") do
      String.to_float(value)
    else
      String.to_integer(value)
    end
  end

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
