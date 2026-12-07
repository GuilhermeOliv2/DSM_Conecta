import threading
from enum import Enum
from io import BytesIO

from matplotlib.backends.backend_agg import FigureCanvasAgg
from matplotlib.figure import Figure


class MetricChart(str, Enum):
    ACTIVE_USERS = "active-users"
    PLATFORMS = "platforms"
    EVENT_PRESENCE = "event-presence"
    SENSOR_READINGS = "sensor-readings"


_RENDER_LOCK = threading.Lock()
_COLORS = ("#A30F19", "#E94D59", "#F28A91", "#F5B6BA", "#77040B")
_BACKGROUND = "#FFFAF9"


def render_metric_chart(
    chart: MetricChart,
    rows: list[dict],
    window_days: int,
) -> bytes:
    with _RENDER_LOCK:
        if chart == MetricChart.PLATFORMS:
            figure = _render_platforms(rows, window_days)
        else:
            titles = {
                MetricChart.ACTIVE_USERS: "Sessões iniciadas por dia",
                MetricChart.EVENT_PRESENCE: "Presenças por dia",
                MetricChart.SENSOR_READINGS: "Leituras de sensores por dia",
            }
            title = titles[chart]
            figure = _render_trend(title, rows, window_days)

        output = BytesIO()
        FigureCanvasAgg(figure).print_png(output)
        return output.getvalue()


def _render_trend(title: str, rows: list[dict], window_days: int) -> Figure:
    figure = Figure(figsize=(7.2, 3.2), dpi=150, facecolor=_BACKGROUND)
    axes = figure.subplots()
    axes.set_facecolor(_BACKGROUND)
    axes.set_title(title, loc="left", fontsize=12, fontweight="bold", pad=12)

    if rows:
        labels = [row["bucket"].strftime("%d/%m") for row in rows]
        values = [row["value"] for row in rows]
        positions = list(range(len(values)))
        axes.fill_between(positions, values, color="#DF3941", alpha=0.13)
        axes.plot(positions, values, color="#C30D19", linewidth=2.2, marker="o")
        tick_count = min(5, len(labels))
        tick_positions = [
            round(index * (len(labels) - 1) / max(tick_count - 1, 1))
            for index in range(tick_count)
        ]
        axes.set_xticks(tick_positions)
        axes.set_xticklabels([labels[index] for index in tick_positions])
        axes.set_ylim(bottom=0)
    else:
        axes.text(
            0.5,
            0.5,
            "Nenhum dado registrado neste período",
            ha="center",
            va="center",
            transform=axes.transAxes,
            color="#665A5A",
            fontsize=10,
        )
        axes.set_xticks([])
        axes.set_yticks([])

    axes.set_ylabel(f"Últimos {window_days} dias", fontsize=8)
    _style_axes(axes)
    figure.subplots_adjust(left=0.10, right=0.99, top=0.86, bottom=0.18)
    return figure


def _render_platforms(rows: list[dict], window_days: int) -> Figure:
    figure = Figure(figsize=(7.2, 3.6), dpi=150, facecolor=_BACKGROUND)
    axes = figure.subplots()
    axes.set_facecolor(_BACKGROUND)
    axes.set_title(
        f"Plataformas nos últimos {window_days} dias",
        loc="left",
        fontsize=12,
        fontweight="bold",
    )

    if rows:
        labels = [row["platform"] for row in rows]
        values = [row["total"] for row in rows]
        total = sum(values)
        wedges, _ = axes.pie(
            values,
            colors=[_COLORS[index % len(_COLORS)] for index in range(len(values))],
            startangle=90,
            counterclock=False,
            wedgeprops={
                "width": 0.32,
                "edgecolor": _BACKGROUND,
                "linewidth": 1.5,
            },
        )
        legend_labels = [
            f"{label}  {value} ({value / total:.1%})"
            for label, value in zip(labels, values)
        ]
        axes.legend(
            wedges,
            legend_labels,
            loc="center left",
            bbox_to_anchor=(0.91, 0.5),
            frameon=False,
            fontsize=9,
            handlelength=0.8,
        )
        axes.set_aspect("equal")
        figure.subplots_adjust(left=0.03, right=0.72, top=0.86, bottom=0.08)
    else:
        axes.text(
            0.5,
            0.5,
            "Nenhuma sessão com plataforma registrada",
            ha="center",
            va="center",
            transform=axes.transAxes,
            color="#665A5A",
            fontsize=10,
        )
        axes.set_axis_off()

    return figure


def _style_axes(axes) -> None:
    axes.grid(True, color="#F0DFDD", linewidth=0.7)
    axes.set_axisbelow(True)
    axes.tick_params(axis="both", colors="#302828", labelsize=8, length=0, pad=6)
    for side in ("top", "right", "left", "bottom"):
        axes.spines[side].set_visible(False)
