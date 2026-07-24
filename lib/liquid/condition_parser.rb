# frozen_string_literal: true

module Liquid
  # Parses comparisons and boolean and/or chains into a Condition. Shared by the
  # if/unless tags and by assign, so behaviour matches across every parse mode.
  module ConditionParser
    SYNTAX                    = /(#{QuotedFragment})\s*([=!<>a-z_]+)?\s*(#{QuotedFragment})?/o
    EXPRESSIONS_AND_OPERATORS = /(?:\b(?:\s?and\s?|\s?or\s?)\b|(?:\s*(?!\b(?:\s?and\s?|\s?or\s?)\b)(?:#{QuotedFragment}|\S+)\s*)+)/o
    BOOLEAN_OPERATORS         = ['and', 'or'].freeze

    class << self
      # Token based parsing for the strict and strict2 error modes.
      def parse_strict(parser, parse_context)
        condition = parse_binary_comparisons(parser, parse_context)
        parser.consume(:end_of_string)
        condition
      end

      def parse_binary_comparisons(parser, parse_context)
        condition       = parse_comparison(parser, parse_context)
        first_condition = condition
        while (op = parser.id?('and') || parser.id?('or'))
          child_condition = parse_comparison(parser, parse_context)
          condition.send(op, child_condition)
          condition = child_condition
        end
        first_condition
      end

      def parse_comparison(parser, parse_context)
        left = Condition.parse_expression(parse_context, parser.expression, safe: true)
        if (op = parser.consume?(:comparison))
          right = Condition.parse_expression(parse_context, parser.expression, safe: true)
          Condition.new(left, op, right)
        else
          Condition.new(left)
        end
      end

      # Regex based parsing for the lax error mode.
      def lax_parse(markup, parse_context)
        expressions = markup.scan(EXPRESSIONS_AND_OPERATORS)
        raise SyntaxError, parse_context.locale.t("errors.syntax.if") unless expressions.pop =~ SYNTAX

        condition = build_condition(parse_context, Regexp.last_match(1), Regexp.last_match(2), Regexp.last_match(3))

        until expressions.empty?
          operator = expressions.pop.to_s.strip

          raise SyntaxError, parse_context.locale.t("errors.syntax.if") unless expressions.pop.to_s =~ SYNTAX

          new_condition = build_condition(parse_context, Regexp.last_match(1), Regexp.last_match(2), Regexp.last_match(3))
          raise SyntaxError, parse_context.locale.t("errors.syntax.if") unless BOOLEAN_OPERATORS.include?(operator)

          new_condition.send(operator, condition)
          condition = new_condition
        end

        condition
      end

      private

      def build_condition(parse_context, left_markup, operator, right_markup)
        Condition.new(
          Condition.parse_expression(parse_context, left_markup),
          operator,
          Condition.parse_expression(parse_context, right_markup),
        )
      end
    end
  end

  # Wraps a Condition so it can stand in for a Variable as a tag's value,
  # rendering to the result of evaluating the condition.
  class ConditionalExpression
    attr_reader :condition

    def initialize(condition)
      @condition = condition
    end

    def render(context)
      @condition.evaluate(context)
    end

    class ParseTreeVisitor < Liquid::ParseTreeVisitor
      def children
        [@node.condition]
      end
    end
  end
end
