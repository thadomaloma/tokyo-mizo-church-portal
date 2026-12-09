# Colours for finance charts. Income/expense are a validated CVD-safe pair
# (indigo/orange, a blue-orange pair that stays apart under protanopia
# and deuteranopia); the green/red money text
# elsewhere always carries a +/− sign, so meaning never rests on colour.
# Each is a CSS variable, defined for the light and dark themes in
# application.css, so inline styles follow the theme; the chart controller
# resolves them to colours for the canvas.
module ChartsHelper
  CHART_COLORS = {
    income: "var(--chart-income)",
    expense: "var(--chart-expense)",
    context: "var(--chart-context)",
    offering: "var(--chart-offering)"
  }.freeze

  def chart_color(key)
    CHART_COLORS.fetch(key)
  end
end
