defmodule MiniDashboardWeb.DatasetController do
  use MiniDashboardWeb, :controller

  alias MiniDashboard.{FHIR, Patients}

  @doc """
  Sends every patient that passed validation as an HL7 FHIR R4 transaction
  Bundle (JSON) download.
  """
  def fhir_export(conn, _params) do
    case Patients.load() do
      {[], %{error: message}} when is_binary(message) ->
        conn
        |> put_status(:not_found)
        |> text(message)

      {records, _report} ->
        send_download(conn, {:binary, FHIR.to_json(records)},
          filename: "heart_failure_fhir_bundle.json",
          content_type: "application/fhir+json"
        )
    end
  end
end
