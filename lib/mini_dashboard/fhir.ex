defmodule MiniDashboard.FHIR do
  @moduledoc """
  Converts patient records into an HL7 FHIR R4 Bundle.

  The result is a `transaction` Bundle, so it can be saved as a file or
  POSTed as-is to a FHIR server (e.g. `POST [base]` on a HAPI test server).
  Each patient becomes:

    * a `Patient` with gender and outcome (`deceasedBoolean`)
    * `Observation`s for age, ejection fraction, lab values, smoking status
      and the follow-up period
    * `Condition`s for heart failure and, when present, diabetes, anaemia
      and hypertension

  No identifiers, names or dates are exported: resources reference each other
  through random `urn:uuid` values that are generated for every export.
  """

  alias MiniDashboard.Patients.Record

  @loinc "http://loinc.org"
  @snomed "http://snomed.info/sct"
  @ucum "http://unitsofmeasure.org"
  @obs_category "http://terminology.hl7.org/CodeSystem/observation-category"
  @clinical_status "http://terminology.hl7.org/CodeSystem/condition-clinical"
  @condition_category "http://terminology.hl7.org/CodeSystem/condition-category"

  # {field, LOINC code, display, category, unit, UCUM code, divisor}
  @quantities [
    {:age, "30525-0", "Age", nil, "years", "a", 1},
    {:ejection_fraction, "10230-1", "Left ventricular Ejection fraction", "exam", "%", "%", 1},
    {:serum_creatinine, "2160-0", "Creatinine [Mass/volume] in Serum or Plasma", "laboratory",
     "mg/dL", "mg/dL", 1},
    {:serum_sodium, "2951-2", "Sodium [Moles/volume] in Serum or Plasma", "laboratory", "mEq/L",
     "meq/L", 1},
    {:creatinine_phosphokinase, "2157-6",
     "Creatine kinase [Enzymatic activity/volume] in Serum or Plasma", "laboratory", "mcg/L",
     "ug/L", 1},
    # Platelets are stored in kiloplatelets/mL (e.g. 265000); ÷ 1000 gives 10^3/µL (265).
    {:platelets, "777-3", "Platelets [#/volume] in Blood by Automated count", "laboratory",
     "10^3/µL", "10*3/uL", 1000}
  ]

  # {field, SNOMED CT code, display}
  @conditions [
    {:diabetes, "73211009", "Diabetes mellitus"},
    {:anaemia, "271737000", "Anemia"},
    {:high_blood_pressure, "38341003", "Hypertensive disorder, systemic arterial"}
  ]

  @doc "Builds a FHIR transaction Bundle (as a map) for the given records."
  def bundle(records) do
    %{
      resourceType: "Bundle",
      type: "transaction",
      timestamp: DateTime.utc_now() |> DateTime.truncate(:second) |> DateTime.to_iso8601(),
      entry: Enum.flat_map(records, &patient_entries/1)
    }
  end

  @doc "Encodes `bundle/1` as pretty-printed FHIR JSON."
  def to_json(records), do: records |> bundle() |> Jason.encode!(pretty: true)

  defp patient_entries(%Record{} = r) do
    patient_ref = urn()

    patient = %{
      resourceType: "Patient",
      gender: Atom.to_string(r.sex),
      deceasedBoolean: r.death_event
    }

    observations =
      Enum.map(@quantities, fn {field, code, display, category, unit, ucum, divisor} ->
        quantity_observation(patient_ref, code, display, category, %{
          value: scale(Map.fetch!(r, field), divisor),
          unit: unit,
          system: @ucum,
          code: ucum
        })
      end)

    conditions =
      for {field, code, display} <- @conditions, Map.fetch!(r, field) do
        condition(patient_ref, code, display)
      end

    resources =
      [
        smoking_observation(patient_ref, r.smoking),
        follow_up_observation(patient_ref, r.time),
        condition(patient_ref, "84114007", "Heart failure")
        | observations
      ] ++ conditions

    [entry(patient_ref, patient) | Enum.map(resources, &entry(urn(), &1))]
  end

  defp scale(value, 1), do: value
  defp scale(value, divisor), do: value / divisor

  defp quantity_observation(patient_ref, code, display, category, quantity) do
    patient_ref
    |> observation(category, coded(@loinc, code, display))
    |> Map.put(:valueQuantity, quantity)
  end

  defp smoking_observation(patient_ref, smoker?) do
    value =
      if smoker?,
        do: coded(@snomed, "77176002", "Smoker"),
        else: coded(@snomed, "8392000", "Non-smoker")

    patient_ref
    |> observation("social-history", coded(@loinc, "72166-2", "Tobacco smoking status"))
    |> Map.put(:valueCodeableConcept, value)
  end

  defp follow_up_observation(patient_ref, days) do
    patient_ref
    |> observation(nil, %{text: "Follow-up period"})
    |> Map.put(:valueQuantity, %{value: days, unit: "days", system: @ucum, code: "d"})
  end

  defp observation(patient_ref, category, code) do
    base = %{
      resourceType: "Observation",
      status: "final",
      code: code,
      subject: %{reference: patient_ref}
    }

    if category,
      do: Map.put(base, :category, [coded(@obs_category, category, nil)]),
      else: base
  end

  defp condition(patient_ref, code, display) do
    %{
      resourceType: "Condition",
      clinicalStatus: coded(@clinical_status, "active", nil),
      category: [coded(@condition_category, "problem-list-item", nil)],
      code: coded(@snomed, code, display),
      subject: %{reference: patient_ref}
    }
  end

  defp coded(system, code, nil), do: %{coding: [%{system: system, code: code}]}

  defp coded(system, code, display),
    do: %{coding: [%{system: system, code: code, display: display}], text: display}

  defp entry(full_url, resource) do
    %{
      fullUrl: full_url,
      resource: resource,
      request: %{method: "POST", url: resource.resourceType}
    }
  end

  # A random (version 4) UUID, used only to link resources inside the Bundle.
  defp urn do
    <<a::48, _::4, b::12, _::2, c::62>> = :crypto.strong_rand_bytes(16)
    <<uuid::128>> = <<a::48, 4::4, b::12, 2::2, c::62>>

    hex = uuid |> Integer.to_string(16) |> String.downcase() |> String.pad_leading(32, "0")

    <<p1::binary-8, p2::binary-4, p3::binary-4, p4::binary-4, p5::binary-12>> = hex
    "urn:uuid:#{p1}-#{p2}-#{p3}-#{p4}-#{p5}"
  end
end
