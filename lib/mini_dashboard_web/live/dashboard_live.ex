defmodule MiniDashboardWeb.DashboardLive do
  use MiniDashboardWeb, :live_view

  alias MiniDashboard.Patients

  @impl true
  def mount(_params, _session, socket) do
    {records, report} = Patients.load()

    {:ok,
     socket
     |> assign(:page_title, "Dashboard")
     |> assign(:summary, Patients.summary(records))
     |> assign(:validation, Map.delete(report, :issues))
     |> stream(:records, records)
     |> stream(:issues, report.issues)}
  end

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash}>
      <section id="dashboard" class="space-y-8">
        <div>
          <h1 class="text-2xl font-semibold tracking-tight">Heart failure clinical records</h1>
          <p class="mt-1 text-sm text-base-content/60">
            {@summary.patients} patients · follow-up of {elem(@summary.follow_up_range, 0)}–{elem(
              @summary.follow_up_range,
              1
            )} days
          </p>
        </div>

        <%!-- Validation on the left, headline numbers in a column on the right (tiles first on mobile) --%>
        <div class="grid gap-6 lg:grid-cols-3 lg:items-start">
          <div class="lg:col-span-2">
            <.validation_panel validation={@validation} issues={@streams.issues} />
          </div>

          <div id="summary" class="order-first grid grid-cols-2 gap-4 lg:order-last lg:grid-cols-1">
            <.stat_tile id="stat-patients" label="Patients" value={@summary.patients} />
            <.stat_tile
              id="stat-deaths"
              label="Deaths during follow-up"
              value={@summary.deaths}
              note={"#{format_number(@summary.mortality_pct, 1)}% of patients"}
            />
            <.stat_tile
              id="stat-age"
              label="Median age"
              value={format_number(@summary.median_age)}
              note="years"
            />
            <.stat_tile
              id="stat-ejection-fraction"
              label="Median ejection fraction"
              value={"#{format_number(@summary.median_ejection_fraction)}%"}
              note="of blood leaving the heart per beat"
            />
          </div>
        </div>

        <%!-- ignore_attributes keeps the open/closed state across LiveView re-renders --%>
        <details
          id="patients"
          class="group overflow-hidden rounded-box border border-base-300 bg-base-100"
          phx-mounted={JS.ignore_attributes(["open"])}
        >
          <summary
            id="patients-toggle"
            class="flex cursor-pointer list-none items-center justify-between gap-4 px-5 py-4 transition-colors hover:bg-base-200/50 [&::-webkit-details-marker]:hidden"
          >
            <div>
              <h2 class="font-semibold">Patients</h2>
              <p class="text-sm text-base-content/60">
                One row per patient in the dataset ({@summary.patients} patients).
              </p>
            </div>
            <span class="flex items-center gap-1.5 text-sm text-base-content/60">
              <span class="group-open:hidden">Show</span>
              <span class="hidden group-open:inline">Hide</span>
              <.icon
                name="hero-chevron-down-mini"
                class="size-5 transition-transform duration-200 group-open:rotate-180"
              />
            </span>
          </summary>
          <div class="overflow-x-auto border-t border-base-300 text-sm tabular-nums">
            <.table id="records" rows={@streams.records}>
              <:col :let={{_id, r}} label="#">{r.id}</:col>
              <:col :let={{_id, r}} label="Age">{format_number(r.age)}</:col>
              <:col :let={{_id, r}} label="Sex">{if r.sex == :male, do: "Male", else: "Female"}</:col>
              <:col :let={{_id, r}} label="Ejection fraction (%)">{r.ejection_fraction}</:col>
              <:col :let={{_id, r}} label="Serum creatinine (mg/dL)">
                {format_number(r.serum_creatinine)}
              </:col>
              <:col :let={{_id, r}} label="Serum sodium (mEq/L)">{r.serum_sodium}</:col>
              <:col :let={{_id, r}} label="CPK (mcg/L)">{r.creatinine_phosphokinase}</:col>
              <:col :let={{_id, r}} label="Platelets (k/mL)">{round(r.platelets / 1000)}</:col>
              <:col :let={{_id, r}} label="Anaemia">{yes_no(r.anaemia)}</:col>
              <:col :let={{_id, r}} label="Diabetes">{yes_no(r.diabetes)}</:col>
              <:col :let={{_id, r}} label="High blood pressure">{yes_no(r.high_blood_pressure)}</:col>
              <:col :let={{_id, r}} label="Smoking">{yes_no(r.smoking)}</:col>
              <:col :let={{_id, r}} label="Follow-up (days)">{r.time}</:col>
              <:col :let={{_id, r}} label="Outcome">
                <span :if={r.death_event} class="inline-flex items-center gap-1 font-medium">
                  <.icon name="hero-x-circle-mini" class="size-4 text-base-content/50" /> Died
                </span>
                <span :if={!r.death_event} class="inline-flex items-center gap-1 text-base-content/70">
                  <.icon name="hero-check-circle-mini" class="size-4 text-base-content/30" /> Survived
                </span>
              </:col>
            </.table>
          </div>
        </details>
      </section>
    </Layouts.app>
    """
  end

  attr :id, :string, required: true
  attr :label, :string, required: true
  attr :value, :any, required: true
  attr :note, :string, default: nil

  defp stat_tile(assigns) do
    ~H"""
    <div
      id={@id}
      class="rounded-box border border-base-300 bg-base-100 p-5 transition-shadow duration-200 hover:shadow-md"
    >
      <p class="text-sm text-base-content/60">{@label}</p>
      <p class="mt-2 text-3xl font-semibold tracking-tight">{@value}</p>
      <p :if={@note} class="mt-1 text-xs text-base-content/60">{@note}</p>
    </div>
    """
  end

  attr :validation, :map, required: true
  attr :issues, :any, required: true

  defp validation_panel(assigns) do
    ~H"""
    <div
      id="validation"
      class="overflow-hidden rounded-box border border-base-300 bg-base-100"
    >
      <div class="flex flex-wrap items-start justify-between gap-4 border-b border-base-300 px-5 py-4">
        <div>
          <h2 class="font-semibold">Data validation</h2>
          <p class="text-sm text-base-content/60">
            Every row is checked before it reaches the dashboard. Rows that fail are left out.
          </p>
        </div>
        <span
          id="validation-status"
          class={[
            "inline-flex items-center gap-1.5 rounded-full px-3 py-1 text-sm font-medium",
            if(validation_ok?(@validation),
              do: "bg-success/10 text-success",
              else: "bg-warning/20 text-base-content"
            )
          ]}
        >
          <%= cond do %>
            <% @validation.error -> %>
              <.icon name="hero-x-circle-mini" class="size-4" /> Dataset could not be loaded
            <% validation_ok?(@validation) -> %>
              <.icon name="hero-check-circle-mini" class="size-4" />
              All {@validation.rows_read} rows passed
            <% true -> %>
              <.icon name="hero-exclamation-triangle-mini" class="size-4" />
              {@validation.rows_rejected} of {@validation.rows_read} rows rejected
          <% end %>
        </span>
      </div>

      <div :if={@validation.error} id="validation-error" class="px-5 py-4 text-sm text-error">
        {@validation.error}
      </div>

      <dl class="grid grid-cols-3 divide-x divide-base-300 border-b border-base-300 text-center">
        <div class="px-4 py-3">
          <dt class="text-xs text-base-content/60">Rows read</dt>
          <dd id="validation-read" class="text-xl font-semibold tabular-nums">
            {@validation.rows_read}
          </dd>
        </div>
        <div class="px-4 py-3">
          <dt class="text-xs text-base-content/60">Accepted</dt>
          <dd id="validation-valid" class="text-xl font-semibold tabular-nums">
            {@validation.rows_valid}
          </dd>
        </div>
        <div class="px-4 py-3">
          <dt class="text-xs text-base-content/60">Rejected</dt>
          <dd id="validation-rejected" class="text-xl font-semibold tabular-nums">
            {@validation.rows_rejected}
          </dd>
        </div>
      </dl>

      <div id="validation-checks" class="border-b border-base-300 px-5 py-3 text-sm">
        <p class="font-medium text-base-content/80">
          Checks performed ({length(@validation.checks)})
        </p>
        <ul class="mt-2 space-y-1">
          <li :for={check <- @validation.checks} class="flex items-start gap-2 text-base-content/70">
            <.icon name="hero-check-mini" class="mt-0.5 size-4 shrink-0 text-success" />
            {check}
          </li>
        </ul>
      </div>

      <div class="overflow-x-auto text-sm">
        <table class="w-full">
          <thead class="text-left text-xs text-base-content/60">
            <tr>
              <th class="px-5 py-2 font-medium">CSV line</th>
              <th class="px-5 py-2 font-medium">Column</th>
              <th class="px-5 py-2 font-medium">Value</th>
              <th class="px-5 py-2 font-medium">Problem</th>
            </tr>
          </thead>
          <tbody id="validation-issues" phx-update="stream">
            <tr class="hidden only:table-row">
              <td colspan="4" class="px-5 py-4 text-center text-base-content/50">
                No problems found.
              </td>
            </tr>
            <tr
              :for={{id, issue} <- @issues}
              id={id}
              class="border-t border-base-300 tabular-nums"
            >
              <td class="px-5 py-2">{issue.line}</td>
              <td class="px-5 py-2 font-mono text-xs">{issue.column || "—"}</td>
              <td class="px-5 py-2 font-mono text-xs">{issue.value || "—"}</td>
              <td class="px-5 py-2">{issue.message}</td>
            </tr>
          </tbody>
        </table>
      </div>
    </div>
    """
  end

  defp validation_ok?(validation),
    do: is_nil(validation.error) and validation.rows_rejected == 0

  defp yes_no(true), do: "Yes"
  defp yes_no(false), do: "No"

  # Integers print as-is; floats print with up to `decimals` places, trailing zeros dropped.
  defp format_number(value, decimals \\ 2)
  defp format_number(value, _decimals) when is_integer(value), do: Integer.to_string(value)

  defp format_number(value, decimals) when is_float(value) do
    value
    |> Float.round(decimals)
    |> :erlang.float_to_binary(decimals: decimals)
    |> String.trim_trailing("0")
    |> String.trim_trailing(".")
  end
end
