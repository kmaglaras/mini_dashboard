defmodule MiniDashboardWeb.DashboardLive do
  use MiniDashboardWeb, :live_view

  alias MiniDashboard.Patients

  @impl true
  def mount(_params, _session, socket) do
    records = Patients.list_records()

    {:ok,
     socket
     |> assign(:page_title, "Dashboard")
     |> assign(:summary, Patients.summary(records))
     |> stream(:records, records)}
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

        <div id="summary" class="grid grid-cols-2 gap-4 lg:grid-cols-4">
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

        <div class="overflow-hidden rounded-box border border-base-300 bg-base-100">
          <div class="border-b border-base-300 px-5 py-4">
            <h2 class="font-semibold">Patients</h2>
            <p class="text-sm text-base-content/60">One row per patient in the dataset.</p>
          </div>
          <div class="overflow-x-auto text-sm tabular-nums">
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
        </div>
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
