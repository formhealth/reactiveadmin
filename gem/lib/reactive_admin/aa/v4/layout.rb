module ReactiveAdmin
  module AA
    module V4
      # AA 4 removed the `columns` and `tabs` components, so a host's `columns do ... end` or `tabs do ... end` fails
      # before any markup exists. These take the same DSL and render AA 3's markup, which HtmlNodes walks, and a plain
      # page of inline CSS and no JS (a flex row; every tab panel shown, the titles linking to them).
      module Layout
        class Columns < ::ActiveAdmin::Component
          def build(*)
            super
            add_class AA.markup[:columns]
            set_attribute(:style, ["display: flex; gap: 1rem", attributes[:style]].compact.join("; "))
          end

          def column(*args, &) = insert_tag(Column, *args, &)
        end

        class Column < ::ActiveAdmin::Component
          SIZES = %i[span max_width min_width].freeze

          def build(options = {})
            super(options.except(*SIZES))
            add_class AA.markup[:column]
            data = V3::ColumnData.attributes(options)
            data.each { |name, value| set_attribute(name, value) }
            set_attribute(:style, [style(data), attributes[:style]].compact.join("; "))
          end

          private

          # Shares the row by span. HtmlNodes validates these attributes the same way.
          def style(data)
            span, max, min = AA.markup.values_at(:column_span, :column_max_width, :column_min_width).map { data[it].to_s }
            max, min = [max, min].map { it if it.match?(HtmlNodes::CSS_LENGTH) }
            ["flex: #{span.match?(/\A[1-9]\d*\z/) ? span : 1} 1 0%", ("max-width: #{max}" if max), "min-width: #{min || 0}"].compact.join("; ")
          end
        end

        class Tabs < ::ActiveAdmin::Component
          def build(*)
            super
            add_class AA.markup[:tabs]
            @titles = ul(class: AA.markup[:nav_tabs])
            @panels = div(class: AA.markup[:tab_content])
          end

          def tab(title, options = {}, &block)
            title = title.to_s.titleize if title.is_a?(Symbol)
            id = options.fetch(:id) { title.parameterize.presence || CGI.escape(title) }
            within(@titles) { li(options.fetch(:html_options, {})) { a(title, href: "##{id}") } }
            within(@panels) { div(options.except(:html_options).merge(id:), &block) }
          end
        end
      end
    end
  end
end
