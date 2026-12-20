defmodule MiniDashboard.Patients.Record do
  @moduledoc """
  One patient row from the heart failure clinical records dataset.

  Yes/no columns are booleans, `sex` is `:male` or `:female`,
  and `time` is the follow-up period in days. `id` is a random key used
  only to tell rows apart; it does not identify the patient.
  """

  defstruct [
    :id,
    :age,
    :anaemia,
    :creatinine_phosphokinase,
    :diabetes,
    :ejection_fraction,
    :high_blood_pressure,
    :platelets,
    :serum_creatinine,
    :serum_sodium,
    :sex,
    :smoking,
    :time,
    :death_event
  ]
end
