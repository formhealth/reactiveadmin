RSpec.describe ReactiveAdmin::AA::V4::Layout do
  def render(&) = Nokogiri::HTML5.fragment(Arbre::Context.new(&).to_s)

  def render_columns(*specs)
    render {
      insert_tag(ReactiveAdmin::AA::V4::Layout::Columns) do
        specs.each { |options| column(**options) { "x" } }
      end
    }
  end

  def attrs(el, *names) = names.to_h { [it, el["data-reactiveadmin-#{it}"]] }.compact

  describe "columns" do
    it "renders the classes and data attributes the walker reads" do
      html = render_columns({span: 2, max_width: 320, min_width: "10rem"}, {})

      expect(html.css("div.columns > div.column").size).to eq(2)
      expect(attrs(html.css(".column").first, "span", "max-width", "min-width")).to eq("span" => "2", "max-width" => "320px", "min-width" => "10rem")
      expect(attrs(html.css(".column").last, "span", "max-width", "min-width")).to be_empty
    end

    it "lays columns out in a flex row that shares the width by span" do
      html = render_columns({span: 2}, {})

      expect(html.at_css(".columns")["style"]).to include("display: flex")
      expect(html.css(".column").map { it["style"] }).to eq(["flex: 2 1 0%; min-width: 0", "flex: 1 1 0%; min-width: 0"])
    end

    it "keeps the host's own style after the layout's" do
      html = render {
        insert_tag(ReactiveAdmin::AA::V4::Layout::Columns, style: "margin-top: 8px") { column(style: "color: red") { "x" } }
      }

      expect(html.at_css(".columns")["style"]).to eq("display: flex; gap: 1rem; margin-top: 8px")
      expect(html.at_css(".column")["style"]).to eq("flex: 1 1 0%; min-width: 0; color: red")
    end

    it "applies width limits that are plain lengths, and no other CSS" do
      html = render_columns({max_width: 320, min_width: "calc(1px)"}, {max_width: "10px; color: red"})

      expect(html.css(".column").map { it["style"] }).to eq(["flex: 1 1 0%; max-width: 320px; min-width: 0", "flex: 1 1 0%; min-width: 0"])
    end

    it "uses a span that is a positive integer, else 1" do
      html = render_columns({span: 0}, {span: 2.5}, {span: "wide"})

      expect(html.css(".column").map { it["style"][/flex: (\d+)/, 1] }).to eq(%w[1 1 1])
    end

    it "keeps extra attributes and content" do
      html = render {
        insert_tag(ReactiveAdmin::AA::V4::Layout::Columns, id: "cols") { column(class: "wide", span: 3) { "hello" } }
      }

      expect(html.at_css("#cols.columns")).to be_present
      expect(html.at_css(".column.wide").text).to eq("hello")
    end
  end

  describe "tabs" do
    let(:html) do
      render {
        insert_tag(ReactiveAdmin::AA::V4::Layout::Tabs) do
          tab("First") { "one" }
          tab(:second_tab, id: "custom") { "two" }
        end
      }
    end

    it "renders AA 3's markup" do
      expect(html.css("div.tabs > ul.nav-tabs > li").map { it.text.strip }).to eq(["First", "Second Tab"])
      expect(html.css("div.tabs > div.tab-content > div").map(&:text)).to eq(%w[one two])
    end

    # Every panel shows and the titles are in-page links, so it isn't an ARIA tablist.
    it "claims no tab roles" do
      expect(html.css("[role]")).to be_empty
    end

    it "links each title to its panel" do
      expect(html.css("li a").map { it["href"] }).to eq(%w[#first #custom])
      expect(html.css(".tab-content > div").map { it["id"] }).to eq(%w[first custom])
    end

    it "falls back to an escaped title when the title has nothing to parameterize" do
      html = render { insert_tag(ReactiveAdmin::AA::V4::Layout::Tabs) { tab("日本") { "x" } } }

      expect(html.at_css("li a")["href"]).to eq("#%E6%97%A5%E6%9C%AC")
    end
  end

  it "is walked into the typed columns and tabs nodes" do
    html = Arbre::Context.new {
      insert_tag(ReactiveAdmin::AA::V4::Layout::Columns) do
        column(span: 2) { "a" }
        column(max_width: "20rem") { "b" }
      end
      insert_tag(ReactiveAdmin::AA::V4::Layout::Tabs) { tab("One") { "x" } }
    }.to_s

    expect(ReactiveAdmin::HtmlNodes.nodes(html)).to eq([
      {type: "columns", children: [
        {type: "column", span: 2, children: [{type: "text", text: "a"}]},
        {type: "column", max_width_css: "20rem", children: [{type: "text", text: "b"}]}
      ]},
      {type: "tabs", children: [{type: "tab", title: "One", children: [{type: "text", text: "x"}]}]}
    ])
  end

  describe "#install_layout" do
    around do |example|
      builders = ::Arbre::Element::BuilderMethods
      saved = %i[columns tabs].to_h { [it, builders.instance_method(it)] }
      saved.each_key { builders.send(:remove_method, it) }
      example.run
    ensure
      saved.each { |name, method| builders.send(:define_method, name, method) }
    end

    it "defines `columns` and `tabs` where ActiveAdmin has none" do
      ReactiveAdmin::AA::V4.instance_method(:install_layout).bind_call(Object.new)

      html = render {
        columns { column(span: 2) { "a" } }
        tabs { tab("T") { "b" } }
      }

      expect(html.css(".columns > .column[data-reactiveadmin-span='2']").size).to eq(1)
      expect(html.css(".tabs .nav-tabs li").map { it.text.strip }).to eq(["T"])
    end

    it "leaves a `columns` or `tabs` the host already defined" do
      host = Class.new(ActiveAdmin::Component) do
        def build(*)
          super
          add_class("host")
        end
      end
      stub_const("HostColumns", host)
      host.builder_method(:columns)

      ReactiveAdmin::AA::V4.instance_method(:install_layout).bind_call(Object.new)

      expect(render { columns { "x" } }.css(".host")).to be_present
      expect(render { tabs { tab("T") { "b" } } }.css(".tabs")).to be_present
    end
  end
end
