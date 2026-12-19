defmodule MiniDashboardWeb.DashboardLive do
  use MiniDashboardWeb, :live_view

  @impl true
  def mount(_params, _session, socket) do
    {:ok, assign(socket, :page_title, "Dashboard")}
  end

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash}>
      <section id="dashboard" class="space-y-8">
        <div>
          <h1 class="text-2xl font-semibold tracking-tight">Dashboard</h1>
          <p class="mt-1 text-sm text-base-content/60">
            An overview of your data will appear here.
          </p>
        </div>

        <div
          id="dashboard-empty"
          class="flex flex-col items-center justify-center rounded-box border-2 border-dashed border-base-300 px-6 py-24 text-center"
        >
          <.icon name="hero-squares-plus" class="size-10 text-base-content/30" />
          <p class="mt-3 font-medium">Nothing here yet</p>
          <p class="mt-1 text-sm text-base-content/60">
            Charts and widgets you add will show up in this space.
          </p>
        </div>
      </section>
    </Layouts.app>
    """
  end
end
