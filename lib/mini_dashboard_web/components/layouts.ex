defmodule MiniDashboardWeb.Layouts do
  @moduledoc """
  This module holds layouts and related functionality.
  """
  use MiniDashboardWeb, :html

  embed_templates("layouts/*")

  @doc """
  Renders app layout.
  """
  attr(:flash, :map, required: true, doc: "the map of flash messages")

  attr(:current_scope, :map,
    default: nil,
    doc: "the current [scope](https://hexdocs.pm/phoenix/scopes.html)"
  )

  slot(:inner_block, required: true)

  def app(assigns) do
    ~H"""
    <header class="sticky top-0 z-10 border-b border-base-300 bg-base-100/80 px-4 backdrop-blur sm:px-6 lg:px-8">
      <div class="mx-auto flex max-w-7xl items-center py-3">
        <.link
          navigate={~p"/"}
          id="brand"
          class="group flex items-center gap-2.5 font-semibold tracking-tight"
        >
          <span class="flex size-8 items-center justify-center rounded-lg bg-primary text-primary-content shadow-sm transition-transform duration-200 group-hover:scale-105">
            <.icon name="hero-chart-bar-square" class="size-5" />
          </span>
          Mini Dashboard
        </.link>
      </div>
    </header>

    <main class="px-4 py-10 sm:px-6 lg:px-8">
      <div class="mx-auto max-w-7xl">
        {render_slot(@inner_block)}
      </div>
    </main>

    <.flash_group flash={@flash} />
    """
  end

  @doc """
  Shows the flash group with standard titles and content.

  """
  attr(:flash, :map, required: true, doc: "the map of flash messages")
  attr(:id, :string, default: "flash-group", doc: "the optional id of flash container")

  def flash_group(assigns) do
    ~H"""
    <div id={@id} aria-live="polite">
      <.flash kind={:info} flash={@flash} />
      <.flash kind={:error} flash={@flash} />

      <.flash
        id="client-error"
        kind={:error}
        title="We can't find the internet"
        phx-disconnected={show(".phx-client-error #client-error") |> JS.remove_attribute("hidden")}
        phx-connected={hide("#client-error") |> JS.set_attribute({"hidden", ""})}
        hidden
      >
        Attempting to reconnect
        <.icon name="hero-arrow-path" class="ml-1 size-3 motion-safe:animate-spin" />
      </.flash>

      <.flash
        id="server-error"
        kind={:error}
        title="Something went wrong!"
        phx-disconnected={show(".phx-server-error #server-error") |> JS.remove_attribute("hidden")}
        phx-connected={hide("#server-error") |> JS.set_attribute({"hidden", ""})}
        hidden
      >
        Attempting to reconnect
        <.icon name="hero-arrow-path" class="ml-1 size-3 motion-safe:animate-spin" />
      </.flash>
    </div>
    """
  end
end
