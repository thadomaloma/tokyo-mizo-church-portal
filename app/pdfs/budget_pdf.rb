# The budget for the church's budget meeting (see BudgetComparison): the
# balance, then income and expenses by group and category, each beside last
# year's budget and what last year actually brought in or cost, with each
# line's note and a subtotal per group, and lines for the treasurer and
# chairman to sign. A draft says so on the first page.
class BudgetPdf
  include PdfStyle

  def initialize(comparison)
    @comparison = comparison
    @unit = comparison.finance_unit
    @year = comparison.year
  end

  def render
    pdf = Prawn::Document.new(page_size: "A4", margin: [ 54, 48, 64, 48 ], info: document_info)
    register_fonts(pdf)

    draw_cover(pdf)
    draw_balance(pdf)
    draw_side(pdf, "Income (expected)", "income")
    draw_side(pdf, "Expenses (planned)", "expense")
    draw_signatures(pdf)
    draw_page_furniture(pdf)

    pdf.render
  end

  private

  attr_reader :comparison, :unit, :year

  def document_info
    { Title: "Tokyo Mizo Church budget — #{year}", Author: "Tokyo Mizo Church", Creator: "Tokyo Mizo Church Finance" }
  end

  def headings
    [ "Category", "#{year - 1} budget", "#{year - 1} actual", "#{year} budget" ]
  end

  def draw_cover(pdf)
    top = pdf.cursor
    pdf.image LOGO_PATH.to_s, at: [ 0, top ], width: 30 if File.exist?(LOGO_PATH)

    pdf.bounding_box([ 40, top + 1 ], width: 260) do
      pdf.font("Newsreader") { pdf.text "Tokyo Mizo Church", size: 15, color: INK }
      pdf.text "BUDGET", size: 7, color: MUTED, character_spacing: 1.2
    end
    pdf.bounding_box([ pdf.bounds.width - 220, top ], width: 220) do
      pdf.text unit.name, size: 9, color: INK, align: :right, style: :medium
      pdf.text "Generated #{Date.current.strftime('%-d %B %Y')}", size: 7.5, color: MUTED, align: :right
    end

    pdf.move_cursor_to(top - 44)
    hairline(pdf)
    pdf.move_down 26
    pdf.text "YEAR", size: 7.5, color: MUTED, character_spacing: 1.2
    pdf.move_down 4
    pdf.font("Newsreader") { pdf.text year.to_s, size: 30, color: INK }
    pdf.move_down 6
    pdf.text status_text, size: 8.5, color: comparison.approved? ? MONEY_IN : MONEY_OUT, style: :medium
    pdf.move_down 4
    pdf.text "#{year - 1} actual is what was received or spent in #{year - 1}; opening balances are left out of income.", size: 8, color: MUTED
    pdf.move_down 18
  end

  def status_text
    budget = comparison.budget
    return "DRAFT: not yet approved" unless comparison.approved?

    "Approved on #{budget.approved_on.strftime('%-d %B %Y')}"
  end

  def draw_balance(pdf)
    section_title(pdf, "Balance")
    income, expense, net = comparison.totals("income"), comparison.totals("expense"), comparison.net
    data = [ headings.dup.tap { |row| row[0] = "" },
             [ "Income", *income.map { |amount| money(amount) } ],
             [ "Expenses", *expense.map { |amount| money(amount) } ],
             [ "Surplus / deficit", *net.map { |amount| signed(amount) } ] ]
    table(pdf, data) do |t|
      t.row(-1).columns(1..3).each { |cell| cell.text_color = cell.content.start_with?("−") ? MONEY_OUT : INK }
    end
  end

  def draw_side(pdf, title, type)
    ensure_space(pdf, 140)
    section_title(pdf, title)
    data = [ headings ]
    group_rows = []
    subtotal_rows = []
    comparison.grouped_rows(type).each do |group, rows, subtotals|
      group_rows << data.size
      data << [ group.upcase, "", "", "" ]
      rows.each do |row|
        data << [ category_cell(row), money(row.previous_budget), money(row.previous_actual), money(row.planned) ]
      end
      subtotal_rows << data.size
      data << [ "#{group} subtotal", *subtotals.map { |amount| money(amount) } ]
    end
    data << [ "Total", *comparison.totals(type).map { |amount| money(amount) } ]
    table(pdf, data) do |t|
      group_rows.each do |index|
        t.row(index).size = 7
        t.row(index).character_spacing = 0.8
        t.row(index).text_color = MUTED
        t.row(index).font_style = :medium
        t.row(index).padding = [ 9, 6, 4, 0 ]
      end
      subtotal_rows.each do |index|
        t.row(index).font_style = :medium
        t.row(index).text_color = SOFT
      end
    end
  end

  # The category name, with its note beneath in small type.
  def category_cell(row)
    return clean(row.name) if row.note.blank?

    { content: "#{markup(row.name)}\n<font size='7'><color rgb='#{MUTED}'>#{markup(row.note)}</color></font>", inline_format: true }
  end

  # Text for Prawn's inline formatting, which knows only &amp; &lt; &gt;.
  def markup(text)
    clean(text).gsub("&", "&amp;").gsub("<", "&lt;").gsub(">", "&gt;")
  end

  def draw_signatures(pdf)
    ensure_space(pdf, 110)
    pdf.move_down 12
    section_title(pdf, "Approved")
    width = (pdf.bounds.width - 40) / 3
    top = pdf.cursor - 34
    [ "Treasurer", "Chairman", "Date" ].each_with_index do |label, index|
      x = index * (width + 20)
      pdf.stroke_color SOFT
      pdf.line_width 0.5
      pdf.stroke_line [ x, top ], [ x + width, top ]
      pdf.text_box label, at: [ x, top - 6 ], width: width, size: 8, color: MUTED
    end
    pdf.move_cursor_to(top - 24)
  end

  def draw_page_furniture(pdf)
    pdf.repeat(:all) do
      pdf.bounding_box([ 0, -18 ], width: pdf.bounds.width, height: 20) do
        hairline(pdf)
        pdf.move_down 7
        pdf.text clean("Tokyo Mizo Church  ·  #{unit.name}  ·  Budget #{year}#{' (draft)' unless comparison.approved?}"), size: 7, color: MUTED
      end
    end
    pdf.number_pages "Page <page> of <total>", at: [ pdf.bounds.width - 120, -25 ], width: 120, align: :right, size: 7, color: MUTED
  end

  # A table with money columns and a bold last row.
  def table(pdf, data)
    pdf.table(data, header: true, width: pdf.bounds.width, column_widths: { 0 => 200 }) do |t|
      style_table(t)
      t.columns(1..3).align = :right
      t.row(-1).font_style = :bold
      t.row(-1).text_color = INK
      t.row(-1).borders = [ :top, :bottom ]
      t.row(-1).border_top_color = INK
      t.row(-1).border_top_width = 0.8
      t.rows(1..-2).each { |cell| cell.text_color = MUTED if cell.content == "¥0" }
      t.column(3).rows(1..-1).font_style = :bold
      yield t if block_given?
    end
    pdf.move_down 24
  end
end
