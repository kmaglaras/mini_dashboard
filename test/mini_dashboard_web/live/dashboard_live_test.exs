defmodule MiniDashboardWeb.DashboardLiveTest do
  use MiniDashboardWeb.ConnCase

  import Phoenix.LiveViewTest

  test "renders the empty dashboard at /", %{conn: conn} do
    {:ok, view, _html} = live(conn, ~p"/")

    assert has_element?(view, "#dashboard")
    assert has_element?(view, "#dashboard-empty")
    assert has_element?(view, "#brand")
  end
end
