module ReactiveAdmin
  module AA
    module V3
      # Prepended to AA's `column`. AA 3 only prints `span:`, `max_width:` and `min_width:` as inline CSS (percent widths
      # with a margin between them), so the DSL's own arguments are kept as data attributes, as passed, for HtmlNodes to read.
      module ColumnData
        def build(options = {})
          super
          ColumnData.attributes(options).each { |name, value| set_attribute(name, value) }
        end

        # AA reads a bare number as pixels.
        def self.attributes(options)
          markup = AA.markup
          {
            markup[:column_span] => options[:span],
            markup[:column_max_width] => options[:max_width]&.to_s&.sub(/\A(\d+)\z/, '\1px'),
            markup[:column_min_width] => options[:min_width]&.to_s&.sub(/\A(\d+)\z/, '\1px')
          }.compact.transform_values(&:to_s)
        end
      end
    end
  end
end
