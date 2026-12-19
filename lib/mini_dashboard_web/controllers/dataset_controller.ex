defmodule MiniDashboardWeb.DatasetController do
  use MiniDashboardWeb, :controller

  alias MiniDashboard.Patients

  @doc """
  Sends the original dataset CSV file as a download.
  """
  def download(conn, _params) do
    path = Patients.dataset_path()

    if File.exists?(path) do
      send_download(conn, {:file, path},
        filename: "heart_failure_clinical_records.csv",
        content_type: "text/csv"
      )
    else
      conn
      |> put_status(:not_found)
      |> text("The dataset file was not found.")
    end
  end
end
