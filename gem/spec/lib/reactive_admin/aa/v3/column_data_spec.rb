RSpec.describe ReactiveAdmin::AA::V3::ColumnData, skip: ("AA 3 only" if ReactiveAdmin::AA.v4?) do
  def render_columns(**options)
    html = Arbre::Context.new {
      columns do
        column(**options) { "a" }
        column { "b" }
      end
    }.to_s
    Nokogiri::HTML5.fragment(html).css(".column")
  end

  it "is installed on AA's column" do
    expect(ActiveAdmin::Views::Column.ancestors.first(2)).to include(described_class)
  end

  it "records span, max_width and min_width as passed" do
    column = render_columns(span: 2, max_width: "320px", min_width: "10rem").first

    expect(column.attributes.transform_values(&:value).slice(*ReactiveAdmin::AA.markup.values_at(:column_span, :column_max_width, :column_min_width))).to eq(
      "data-reactiveadmin-span" => "2", "data-reactiveadmin-max-width" => "320px", "data-reactiveadmin-min-width" => "10rem"
    )
  end

  it "turns a bare number into pixels, as AA does" do
    column = render_columns(max_width: 320, min_width: "200").first

    expect(column["data-reactiveadmin-max-width"]).to eq("320px")
    expect(column["data-reactiveadmin-min-width"]).to eq("200px")
  end

  it "adds nothing for options that weren't given" do
    plain = render_columns.last

    expect(plain.attribute_nodes.map(&:name).grep(/\Adata-/)).to be_empty
  end

  it "records what it is given, leaving the values to the reader to validate" do
    column = render_columns(span: 2.5, max_width: "calc(1px)").first

    expect([column["data-reactiveadmin-span"], column["data-reactiveadmin-max-width"]]).to eq(%w[2.5 calc(1px)])
  end

  it "keeps AA's own markup and inline styles" do
    first, second = render_columns(span: 2, max_width: 320).to_a

    expect(first["class"]).to eq("column")
    expect(first["style"]).to eq("width: 66.0%; max-width: 320px; margin-right: 2%;")
    expect(second["style"]).to eq("width: 32.0%;")
  end

  it "doesn't mutate the options it was passed" do
    options = {span: 2, max_width: 320}
    Arbre::Context.new { columns { column(options) { "a" } } }.to_s

    expect(options).to eq(span: 2, max_width: 320)
  end
end
