defmodule MiniDashboardWeb.PageController do
  use MiniDashboardWeb, :controller

  def home(conn, _params) do
    render(conn, :home)
  end
end
