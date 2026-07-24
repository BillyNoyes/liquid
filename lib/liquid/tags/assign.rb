# frozen_string_literal: true

module Liquid
  # @liquid_public_docs
  # @liquid_type tag
  # @liquid_category variable
  # @liquid_name assign
  # @liquid_summary
  #   Creates a new variable.
  # @liquid_description
  #   You can create variables of any [basic type](/docs/api/liquid/basics#types), [object](/docs/api/liquid/objects), or object property.
  #
  #   > Caution:
  #   > Predefined Liquid objects can be overridden by variables with the same name.
  #   > To make sure that you can access all Liquid objects, make sure that your variable name doesn't match a predefined object's name.
  # @liquid_syntax
  #   {% assign variable_name = value %}
  # @liquid_syntax_keyword variable_name The name of the variable being created.
  # @liquid_syntax_keyword value The value you want to assign to the variable.
  class Assign < Tag
    include ParserSwitching

    Syntax = /(#{VariableSignature}+)\s*=\s*(.*)\s*/om

    # Cheap check for whether the RHS is worth parsing as a condition.
    ConditionHint = /[<>=!]|\b(?:and|or|contains)\b/

    # A complete lax comparison, with operands on both sides. Incomplete ones
    # (e.g. `false >`) stay lax-tolerant rather than becoming a condition.
    LaxComparison = /\A\s*#{QuotedFragment}\s+(?:==|!=|<>|<=|>=|<|>|contains)\s+#{QuotedFragment}\s*\z/o

    # @api private
    def self.raise_syntax_error(parse_context)
      raise Liquid::SyntaxError, parse_context.locale.t('errors.syntax.assign')
    end

    attr_reader :to, :from

    def initialize(tag_name, markup, parse_context)
      super
      parse_with_selected_parser(markup)
    end

    def lax_parse(markup)
      if markup =~ Syntax
        @to   = Regexp.last_match(1)
        @from = parse_from(Regexp.last_match(2), strict2: false)
      else
        self.class.raise_syntax_error(parse_context)
      end
    end

    def strict_parse(markup)
      lax_parse(markup)
    end

    def strict2_parse(markup)
      unless markup =~ Syntax
        self.class.raise_syntax_error(parse_context)
      end

      lhs = Regexp.last_match(1).strip
      rhs = Regexp.last_match(2)

      p = @parse_context.new_parser(lhs)
      @to = p.consume(:id)
      p.consume(:end_of_string)

      @from = parse_from(rhs, strict2: true)
    end

    def render_to_output_buffer(context, output)
      val = @from.render(context)
      context.scopes.last[@to] = val
      context.resource_limits.increment_assign_score(assign_score_of(val))
      output
    end

    def blank?
      true
    end

    private

    # The RHS is normally a Variable; a condition such as `b > c` assigns the
    # boolean result. Anything not unambiguously a condition falls back to
    # Variable, leaving plain and filtered assignments unchanged.
    def parse_from(markup, strict2:)
      return Variable.new(markup, parse_context) unless condition_rhs?(markup, strict2: strict2)

      condition = parse_condition(markup, strict2: strict2)
      if condition && (condition.operator || condition.child_condition)
        ConditionalExpression.new(condition)
      else
        Variable.new(markup, parse_context)
      end
    end

    # In lax mode a condition must be a complete comparison or boolean chain
    # with no filter; strict2 leaves the incomplete-input check to the tokenizer.
    def condition_rhs?(markup, strict2:)
      return false unless ConditionHint.match?(markup)
      return true if strict2
      return false if filtered?(markup)

      LaxComparison.match?(markup) || markup.scan(ConditionParser::EXPRESSIONS_AND_OPERATORS).length > 1
    end

    def filtered?(markup)
      markup.gsub(QuotedString, "").include?("|")
    end

    def parse_condition(markup, strict2:)
      if strict2
        ConditionParser.parse_strict(@parse_context.new_parser(markup), parse_context)
      else
        ConditionParser.lax_parse(markup, parse_context)
      end
    rescue SyntaxError
      # Not a well-formed condition; fall back to treating the RHS as a
      # Variable, which reproduces the pre-existing behaviour exactly.
      nil
    end

    def assign_score_of(val)
      if val.instance_of?(String)
        val.bytesize
      elsif val.instance_of?(Array)
        sum = 1
        # Uses #each to avoid extra allocations.
        val.each { |child| sum += assign_score_of(child) }
        sum
      elsif val.instance_of?(Hash)
        sum = 1
        val.each do |key, entry_value|
          sum += assign_score_of(key)
          sum += assign_score_of(entry_value)
        end
        sum
      else
        1
      end
    end

    class ParseTreeVisitor < Liquid::ParseTreeVisitor
      def children
        [@node.from]
      end
    end
  end
end
