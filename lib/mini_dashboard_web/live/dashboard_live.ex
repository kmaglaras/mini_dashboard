defmodule MiniDashboardWeb.DashboardLive do
  use MiniDashboardWeb, :live_view

  import MiniDashboardWeb.Charts

  alias MiniDashboard.{FHIR, Patients}
  alias MiniDashboard.Patients.Analysis

  @tabs [
    {"overview", "Patient Overview & Risk Factors", "hero-user-group"},
    {"lab", "Clinical & Laboratory Assessment", "hero-beaker"},
    {"outcome", "Clinical Outcome Analysis", "hero-heart"}
  ]

  @sections [
    {"dataset", "Dataset values", "hero-table-cells"},
    {"validation", "Validation results", "hero-shield-check"},
    {"analysis", "Analysis", "hero-chart-bar"}
  ]

  @sex_options [{"All", "all"}, {"Male", "male"}, {"Female", "female"}]

  @impl true
  def mount(_params, _session, socket) do
    {records, report} = Patients.load()
    {min_age, max_age} = bounds = Analysis.age_bounds(records)

    {:ok,
     socket
     |> assign(:page_title, "Dashboard")
     |> assign(:tabs, @tabs)
     |> assign(:tab, "overview")
     |> assign(:all_records, records)
     |> assign(:age_bounds, bounds)
     |> assign(:validation, Map.delete(report, :issues))
     |> assign(:issues, report.issues)
     |> assign(:lab_parameter, Analysis.lab_parameter("ejection_fraction"))
     |> apply_filters(%{sex: :all, min_age: min_age, max_age: max_age})}
  end

  # The sidebar sets ?view=. Streams are only kept in the page while their
  # section is shown, so each section re-sends its rows when it is opened.
  @impl true
  def handle_params(params, _uri, socket) do
    view =
      if params["view"] in Enum.map(@sections, &elem(&1, 0)), do: params["view"], else: "dataset"

    {_id, label, _icon} = List.keyfind(@sections, view, 0)

    socket =
      socket
      |> assign(:view, view)
      |> assign(:page_title, label)

    socket =
      case view do
        "validation" -> stream(socket, :issues, socket.assigns.issues, reset: true)
        "dataset" -> stream(socket, :records, socket.assigns.all_records, reset: true)
        _analysis -> socket
      end

    {:noreply, socket}
  end

  @impl true
  def handle_event("filter", %{"filters" => params} = all_params, socket) do
    {low, high} = socket.assigns.age_bounds
    min_age = params |> Map.get("min_age") |> to_age(low) |> clamp(low, high)
    max_age = params |> Map.get("max_age") |> to_age(high) |> clamp(low, high)

    # Keep min <= max by moving whichever slider the user did not touch.
    {min_age, max_age} =
      cond do
        min_age <= max_age -> {min_age, max_age}
        all_params["_target"] == ["filters", "max_age"] -> {max_age, max_age}
        true -> {min_age, min_age}
      end

    sex = Map.get(%{"male" => :male, "female" => :female}, params["sex"], :all)

    {:noreply, apply_filters(socket, %{sex: sex, min_age: min_age, max_age: max_age})}
  end

  def handle_event("reset_filters", _params, socket) do
    {min_age, max_age} = socket.assigns.age_bounds
    {:noreply, apply_filters(socket, %{sex: :all, min_age: min_age, max_age: max_age})}
  end

  def handle_event("select_tab", %{"tab" => tab}, socket) do
    tab = if tab in Enum.map(@tabs, &elem(&1, 0)), do: tab, else: "overview"
    {:noreply, assign(socket, :tab, tab)}
  end

  def handle_event("export_fhir", %{"id" => id}, socket) do
    case Enum.find(socket.assigns.all_records, &(&1.id == id)) do
      nil ->
        {:noreply, put_flash(socket, :error, "That patient is no longer available.")}

      record ->
        {:noreply,
         push_event(socket, "download", %{
           filename: "patient_#{String.slice(id, 0, 8)}_fhir_bundle.json",
           content: FHIR.to_json([record]),
           mime: "application/fhir+json"
         })}
    end
  end

  def handle_event("select_lab", %{"lab" => %{"parameter" => name}}, socket) do
    socket = assign(socket, :lab_parameter, Analysis.lab_parameter(name))
    {:noreply, assign_lab(socket)}
  end

  defp apply_filters(socket, filters) do
    %{all_records: all} = socket.assigns
    records = Analysis.filter(all, filters.sex, filters.min_age, filters.max_age)

    form_params = %{
      "sex" => Atom.to_string(filters.sex),
      "min_age" => filters.min_age,
      "max_age" => filters.max_age
    }

    socket
    |> assign(:filters, filters)
    |> assign(:filter_form, to_form(form_params, as: :filters))
    |> assign(:filtered, records)
    |> assign(:summary, Patients.summary(records))
    |> assign(:age_histogram, age_bars(records, socket.assigns.age_bounds))
    |> assign(:sex_split, Analysis.sex_split(records))
    |> assign(:risk_factors, Analysis.risk_factors(records))
    |> assign(:outcome, Analysis.outcome_split(records))
    |> assign(:comparison, Analysis.outcome_comparison(records))
    |> assign_lab()
  end

  defp assign_lab(socket) do
    %{filtered: records, all_records: all, lab_parameter: parameter, filters: filters} =
      socket.assigns

    stats = Analysis.lab_stats(records, all, parameter)

    socket
    |> assign(:lab, stats)
    |> assign(:lab_bars, lab_bars(stats, parameter))
    |> assign(:lab_band, lab_band(stats, Analysis.reference_range(parameter, filters.sex)))
    |> assign(:lab_sex, filters.sex)
    |> assign(:lab_form, to_form(%{"parameter" => Atom.to_string(parameter.field)}, as: :lab))
  end

  defp age_bars(records, bounds) do
    for bin <- Analysis.age_histogram(records, bounds) do
      Map.put(bin, :tooltip, "Age #{bin.label}: #{bin.count} patients")
    end
  end

  defp lab_bars(stats, parameter) do
    for bin <- stats.histogram do
      range = "#{format_number(bin.from, 1)}–#{format_number(bin.to, 1)}"

      %{
        label: "#{round_label(bin.from)}–#{round_label(bin.to)}",
        count: bin.count,
        tooltip: "#{range} #{parameter.unit}: #{bin.count} patients"
      }
    end
  end

  # Where the reference range sits on the histogram's x scale, in percent.
  defp lab_band(%{scale: {lo, hi}}, {low, high}) when hi > lo do
    to_pct = fn v -> (min(max(v, lo), hi) - lo) / (hi - lo) * 100 end
    from = to_pct.(low)
    to = to_pct.(high)

    # Narrow bands skip the label so it doesn't cover the bar counts;
    # the caption above the chart explains the shading either way.
    label = if to - from >= 20, do: "Reference range"

    if to > from, do: %{from_pct: from, to_pct: to, label: label}, else: nil
  end

  defp lab_band(_stats, _range), do: nil

  defp range_text({low, high}, unit), do: "#{format_number(low)}–#{format_number(high)} #{unit}"

  defp round_label(value) when value >= 10, do: Integer.to_string(round(value))
  defp round_label(value), do: format_number(value * 1.0, 1)

  defp to_age(nil, default), do: default

  defp to_age(value, default) do
    case Integer.parse(value) do
      {age, _} -> age
      :error -> default
    end
  end

  defp clamp(value, low, high), do: value |> max(low) |> min(high)

  defp filters_active?(filters, {low, high}),
    do: filters.sex != :all or filters.min_age != low or filters.max_age != high

  @impl true
  def render(assigns) do
    assigns = assign(assigns, sex_options: @sex_options, sections: @sections)

    ~H"""
    <Layouts.app flash={@flash}>
      <div class="grid gap-6 lg:grid-cols-[13rem_1fr] lg:items-start">
        <nav
          id="sidebar"
          aria-label="Sections"
          class="lg:sticky lg:top-24"
        >
          <p class="mb-2 hidden px-3 text-xs font-medium uppercase tracking-wider text-base-content/50 lg:block">
            Heart failure records
          </p>
          <ul class="flex gap-1 overflow-x-auto lg:flex-col">
            <li :for={{id, label, icon} <- @sections} class="shrink-0">
              <.link
                patch={~p"/?#{[view: id]}"}
                id={"nav-#{id}"}
                aria-current={if @view == id, do: "page"}
                class={[
                  "group flex items-center gap-3 rounded-field px-3 py-2.5 text-sm font-medium transition-colors duration-150",
                  if(@view == id,
                    do: "bg-primary/10 text-base-content",
                    else: "text-base-content/70 hover:bg-base-200 hover:text-base-content"
                  )
                ]}
              >
                <.icon
                  name={icon}
                  class={[
                    "size-5 transition-colors",
                    if(@view == id,
                      do: "text-primary",
                      else: "text-base-content/40 group-hover:text-base-content/70"
                    )
                  ]}
                />
                {label}
                <span
                  :if={id == "validation"}
                  class={[
                    "ml-auto size-2 rounded-full",
                    if(validation_ok?(@validation), do: "bg-success", else: "bg-warning")
                  ]}
                  title={
                    if validation_ok?(@validation), do: "All rows passed", else: "Problems found"
                  }
                >
                </span>
              </.link>
            </li>
          </ul>
        </nav>

        <section id={"view-#{@view}"} class="min-w-0 space-y-6">
          <%= case @view do %>
            <% "validation" -> %>
              <.section_header
                title="Validation results"
                subtitle="How the dataset file was checked before use."
              />
              <.validation_panel validation={@validation} issues={@streams.issues} />
            <% "dataset" -> %>
              <.section_header
                title="Dataset values"
                subtitle={"All #{length(@all_records)} patients that passed validation, one row each."}
              >
              </.section_header>
              <div id="outcome-key" class="flex items-center gap-4 text-xs text-base-content/70">
                <span>Row colour shows the outcome:</span>
                <span class="inline-flex items-center gap-1.5">
                  <span class="size-3 rounded-sm border border-green-200 bg-green-50"></span> Survived
                </span>
                <span class="inline-flex items-center gap-1.5">
                  <span class="size-3 rounded-sm border border-red-200 bg-red-50/50"></span> Died
                </span>
              </div>
              <%!-- Saves the FHIR bundles pushed by the "export_fhir" event as files --%>
              <div id="fhir-download" phx-hook=".FileDownload" class="hidden"></div>
              <script :type={Phoenix.LiveView.ColocatedHook} name=".FileDownload">
                export default {
                  mounted() {
                    this.handleEvent("download", ({filename, content, mime}) => {
                      const url = URL.createObjectURL(new Blob([content], {type: mime}))
                      const link = document.createElement("a")
                      link.href = url
                      link.download = filename
                      document.body.appendChild(link)
                      link.click()
                      link.remove()
                      URL.revokeObjectURL(url)
                    })
                  }
                }
              </script>
              <div
                id="patients"
                class="overflow-hidden rounded-box border border-base-300 bg-base-100"
              >
                <%!-- Tighter cells and smaller headers so all 14 columns fit without scrolling --%>
                <div class="overflow-x-auto text-sm tabular-nums [&_td]:px-2 [&_td]:text-center [&_th]:px-2 [&_th]:text-center [&_th]:text-xs">
                  <.table
                    id="records"
                    rows={@streams.records}
                    zebra={false}
                    row_class={fn {_id, r} -> outcome_row_class(r) end}
                  >
                    <:col :let={{_id, r}} label="Age" unit="years">
                      {format_number(r.age)}
                      <span class="sr-only">{if r.death_event, do: "Died", else: "Survived"}</span>
                    </:col>
                    <:col :let={{_id, r}} label="Sex">
                      {if r.sex == :male, do: "Male", else: "Female"}
                    </:col>
                    <:col :let={{_id, r}} label="Ejection" label2="fraction" unit="%">
                      {r.ejection_fraction}
                    </:col>
                    <:col :let={{_id, r}} label="Serum" label2="creatinine" unit="mg/dL">
                      {format_number(r.serum_creatinine)}
                    </:col>
                    <:col :let={{_id, r}} label="Serum" label2="sodium" unit="mEq/L">
                      {r.serum_sodium}
                    </:col>
                    <:col :let={{_id, r}} label="CPK" unit="mcg/L">{r.creatinine_phosphokinase}</:col>
                    <:col :let={{_id, r}} label="Platelets" unit="×10³/µL">
                      {round(r.platelets / 1000)}
                    </:col>
                    <:col :let={{_id, r}} label="Anaemia"><.yes_no value={r.anaemia} /></:col>
                    <:col :let={{_id, r}} label="Diabetes"><.yes_no value={r.diabetes} /></:col>
                    <:col :let={{_id, r}} label="High blood" label2="pressure">
                      <.yes_no value={r.high_blood_pressure} />
                    </:col>
                    <:col :let={{_id, r}} label="Smoking"><.yes_no value={r.smoking} /></:col>
                    <:col :let={{_id, r}} label="Follow-up" unit="days">{r.time}</:col>
                    <:col :let={{_id, r}} label="FHIR">
                      <button
                        type="button"
                        id={"export-fhir-#{r.id}"}
                        phx-click="export_fhir"
                        phx-value-id={r.id}
                        title="Export this patient as a FHIR bundle"
                        aria-label="Export this patient as a FHIR bundle"
                        class="inline-flex items-center justify-center rounded-field p-1.5 text-base-content/60 transition duration-150 hover:bg-base-200 hover:text-base-content active:scale-95 phx-click-loading:opacity-50"
                      >
                        <.icon name="hero-arrow-down-tray-mini" class="size-4" />
                      </button>
                    </:col>
                  </.table>
                </div>
              </div>
            <% _analysis -> %>
              <.section_header
                title="Analysis"
                subtitle={"Showing #{@summary.patients} of #{length(@all_records)} patients · follow-up of #{elem(@summary.follow_up_range, 0)}–#{elem(@summary.follow_up_range, 1)} days"}
              />
              <.form
                for={@filter_form}
                id="filters"
                phx-change="filter"
                class="grid items-end gap-x-6 gap-y-2 rounded-box border border-base-300 bg-base-100 px-5 pt-4 pb-2 sm:grid-cols-2 lg:grid-cols-[12rem_1fr_1fr_auto]"
              >
                <.input
                  field={@filter_form[:sex]}
                  type="select"
                  label="Gender"
                  options={@sex_options}
                />
                <.input
                  field={@filter_form[:min_age]}
                  type="range"
                  label={"Minimum age · #{@filters.min_age}"}
                  min={elem(@age_bounds, 0)}
                  max={elem(@age_bounds, 1)}
                  step="1"
                  class="age-range w-full"
                />
                <.input
                  field={@filter_form[:max_age]}
                  type="range"
                  label={"Maximum age · #{@filters.max_age}"}
                  min={elem(@age_bounds, 0)}
                  max={elem(@age_bounds, 1)}
                  step="1"
                  class="age-range w-full"
                />
                <button
                  type="button"
                  id="reset-filters"
                  phx-click="reset_filters"
                  disabled={!filters_active?(@filters, @age_bounds)}
                  class="mb-3 inline-flex items-center justify-center gap-1.5 rounded-field border border-base-300 px-3 py-2 text-sm transition-colors hover:bg-base-200 disabled:cursor-default disabled:opacity-40 disabled:hover:bg-transparent"
                >
                  <.icon name="hero-arrow-path-mini" class="size-4" /> Reset
                </button>
              </.form>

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

              <div id="tabs" class="overflow-hidden rounded-box border border-base-300 bg-base-100">
                <div
                  role="tablist"
                  class="flex overflow-x-auto overflow-y-hidden border-b border-base-300"
                >
                  <button
                    :for={{id, label, icon} <- @tabs}
                    type="button"
                    role="tab"
                    id={"tab-#{id}"}
                    aria-selected={to_string(@tab == id)}
                    phx-click="select_tab"
                    phx-value-tab={id}
                    class={[
                      "inline-flex shrink-0 items-center gap-2 border-b-2 px-5 py-3.5 text-sm font-medium transition-colors",
                      if(@tab == id,
                        do: "border-primary text-base-content",
                        else: "border-transparent text-base-content/60 hover:text-base-content"
                      )
                    ]}
                  >
                    <.icon name={icon} class="size-4" /> {label}
                  </button>
                </div>

                <div class="p-5">
                  <%= cond do %>
                    <% @summary.patients == 0 -> %>
                      <div id="no-patients" class="py-16 text-center text-base-content/60">
                        <.icon name="hero-funnel" class="mx-auto size-8 text-base-content/30" />
                        <p class="mt-2">No patients match these filters.</p>
                      </div>
                    <% @tab == "overview" -> %>
                      <.overview_tab
                        age_histogram={@age_histogram}
                        sex_split={@sex_split}
                        risk_factors={@risk_factors}
                      />
                    <% @tab == "lab" -> %>
                      <.lab_tab
                        lab={@lab}
                        lab_form={@lab_form}
                        parameter={@lab_parameter}
                        bars={@lab_bars}
                        band={@lab_band}
                        sex={@lab_sex}
                      />
                    <% @tab == "outcome" -> %>
                      <.outcome_tab outcome={@outcome} comparison={@comparison} />
                  <% end %>
                </div>
              </div>
          <% end %>
        </section>
      </div>
    </Layouts.app>
    """
  end

  attr :title, :string, required: true
  attr :subtitle, :string, default: nil
  slot :actions, doc: "buttons shown on the far right of the title"

  defp section_header(assigns) do
    ~H"""
    <div class="flex flex-wrap items-start justify-between gap-4">
      <div>
        <h1 class="text-2xl font-semibold tracking-tight">{@title}</h1>
        <p :if={@subtitle} class="mt-1 text-sm text-base-content/60">{@subtitle}</p>
      </div>
      <div :if={@actions != []} class="flex shrink-0 items-center gap-2">
        {render_slot(@actions)}
      </div>
    </div>
    """
  end

  ## Tab 1

  attr :age_histogram, :list, required: true
  attr :sex_split, :list, required: true
  attr :risk_factors, :list, required: true

  defp overview_tab(assigns) do
    ~H"""
    <div id="tab-panel-overview" class="grid gap-8 lg:grid-cols-5">
      <div class="lg:col-span-3">
        <h3 class="font-medium">Age distribution</h3>
        <p class="mb-4 text-sm text-base-content/60">Patients per 5-year age band</p>
        <.column_chart id="age-chart" bars={@age_histogram} />
      </div>

      <div class="space-y-8 lg:col-span-2">
        <div>
          <h3 class="font-medium">Sex</h3>
          <p class="mb-4 text-sm text-base-content/60">Share of patients</p>
          <.bar_list id="sex-chart" rows={@sex_split} />
        </div>
        <div>
          <h3 class="font-medium">Risk factors</h3>
          <p class="mb-4 text-sm text-base-content/60">Share of patients with each condition</p>
          <.bar_list id="risk-chart" rows={@risk_factors} />
        </div>
      </div>
    </div>
    """
  end

  ## Tab 2

  attr :lab, :map, required: true
  attr :lab_form, :any, required: true
  attr :parameter, :map, required: true
  attr :bars, :list, required: true
  attr :band, :map, default: nil
  attr :sex, :atom, default: :all

  defp lab_tab(assigns) do
    assigns = assign(assigns, :options, Analysis.lab_parameter_options())

    ~H"""
    <div id="tab-panel-lab" class="space-y-6">
      <.form for={@lab_form} id="lab-form" phx-change="select_lab" class="max-w-sm">
        <.input field={@lab_form[:parameter]} type="select" label="Parameter" options={@options} />
      </.form>

      <div class="grid gap-8 lg:grid-cols-5">
        <div class="lg:col-span-3">
          <h3 class="font-medium">{@parameter.label} distribution</h3>
          <p id="lab-reference" class="mb-4 text-sm text-base-content/60">
            Patients per range, in {@parameter.unit}. The shaded area is the typical adult reference range
            <%= if Map.has_key?(@parameter, :female) do %>
              for {if @sex == :female, do: "women", else: "men"} ({range_text(
                Analysis.reference_range(@parameter, @sex),
                @parameter.unit
              )}; {if @sex == :female, do: "men", else: "women"} {range_text(
                Analysis.reference_range(@parameter, if(@sex == :female, do: :male, else: :female)),
                @parameter.unit
              )}). Each patient is compared with the range for their sex.
            <% else %>
              ({range_text(@parameter.range, @parameter.unit)}).
            <% end %>
            Source:
            <a
              href={@parameter.url}
              target="_blank"
              rel="noopener noreferrer"
              class="underline decoration-base-content/30 underline-offset-2 transition-colors hover:text-base-content"
            >
              {@parameter.source}
            </a>
          </p>
          <.column_chart id="lab-chart" bars={@bars} band={@band} />
        </div>

        <div class="space-y-6 lg:col-span-2">
          <dl id="lab-stats" class="grid grid-cols-2 gap-3">
            <div :for={
              {label, value} <- [
                {"Mean", @lab.mean},
                {"Median", @lab.median},
                {"Minimum", @lab.min},
                {"Maximum", @lab.max}
              ]
            }>
              <dt class="text-xs text-base-content/60">{label}</dt>
              <dd class="text-xl font-semibold tabular-nums">
                {format_number(value, 1)}
                <span class="text-sm font-normal text-base-content/60">{@parameter.unit}</span>
              </dd>
            </div>
          </dl>
          <div>
            <h3 class="font-medium">Compared with the reference range</h3>
            <p class="mb-4 text-sm text-base-content/60">Share of patients</p>
            <.bar_list id="lab-ranges" rows={@lab.ranges} />
          </div>
        </div>
      </div>
    </div>
    """
  end

  ## Tab 3

  attr :outcome, :map, required: true
  attr :comparison, :list, required: true

  defp outcome_tab(assigns) do
    ~H"""
    <div id="tab-panel-outcome" class="space-y-8">
      <div>
        <h3 class="font-medium">Outcome during follow-up</h3>
        <p class="mb-4 text-sm text-base-content/60">
          Patients who died during the follow-up period vs. those with no recorded death
        </p>
        <.outcome_donut id="outcome-chart" outcome={@outcome} />
      </div>

      <div>
        <div class="mb-4 flex flex-wrap items-end justify-between gap-2">
          <div>
            <h3 class="font-medium">Survived vs. died</h3>
            <p class="text-sm text-base-content/60">Mean value in each group</p>
          </div>
          <.outcome_legend />
        </div>
        <div id="outcome-comparison" class="grid gap-4 sm:grid-cols-2 lg:grid-cols-5">
          <.compare_card
            :for={measure <- @comparison}
            id={"compare-#{measure.field}"}
            measure={measure}
          />
        </div>
      </div>
    </div>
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
            <tr id="validation-issues-empty" class="hidden only:table-row">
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

  # Pale red for patients who died, light green for survivors.
  defp outcome_row_class(%{death_event: true}),
    do: "bg-red-50/50 transition-colors hover:bg-red-50"

  defp outcome_row_class(_record), do: "bg-green-50 transition-colors hover:bg-green-100"

  attr :value, :boolean, required: true

  # check.png for yes, cancel.png for no (in priv/static/images); alt text keeps it readable for screen readers.
  defp yes_no(assigns) do
    ~H"""
    <img :if={@value} src={~p"/images/check.png"} alt="Yes" title="Yes" class="mx-auto size-5" />
    <img :if={!@value} src={~p"/images/cancel.png"} alt="No" title="No" class="mx-auto size-5" />
    """
  end
end
