# frozen_string_literal: true

require 'test_helper'

# Assigning the result of a condition, e.g. {% assign big = product.price > 100 %}.
class AssignConditionTest < Minitest::Test
  include Liquid

  MODES = [:lax, :strict, :strict2].freeze

  def test_greater_than
    assert_all_modes("true", "{% assign x = product.price > 100 %}{{ x }}", "product" => { "price" => 150 })
    assert_all_modes("false", "{% assign x = product.price > 100 %}{{ x }}", "product" => { "price" => 50 })
  end

  def test_less_than
    assert_all_modes("true", "{% assign x = a < b %}{{ x }}", "a" => 1, "b" => 2)
    assert_all_modes("false", "{% assign x = a < b %}{{ x }}", "a" => 5, "b" => 2)
  end

  def test_greater_than_or_equal
    assert_all_modes("true", "{% assign x = a >= b %}{{ x }}", "a" => 2, "b" => 2)
  end

  def test_less_than_or_equal
    assert_all_modes("true", "{% assign x = a <= b %}{{ x }}", "a" => 2, "b" => 2)
  end

  def test_equals
    assert_all_modes("true", "{% assign x = a == b %}{{ x }}", "a" => 1, "b" => 1)
    assert_all_modes("false", "{% assign x = a == b %}{{ x }}", "a" => 1, "b" => 2)
  end

  def test_not_equals
    assert_all_modes("true", "{% assign x = a != b %}{{ x }}", "a" => 1, "b" => 2)
    assert_all_modes("true", "{% assign x = a <> b %}{{ x }}", "a" => 1, "b" => 2)
  end

  def test_contains
    assert_all_modes("true", "{% assign x = tags contains 'sale' %}{{ x }}", "tags" => ['new', 'sale'])
    assert_all_modes("false", "{% assign x = tags contains 'sale' %}{{ x }}", "tags" => ['new'])
  end

  def test_string_comparison
    assert_all_modes("true", "{% assign x = a == 'yes' %}{{ x }}", "a" => "yes")
  end

  def test_comparison_against_literal_false
    assert_all_modes("true", "{% assign x = a == false %}{{ x }}", "a" => false)
  end

  def test_boolean_and
    assert_all_modes("true", "{% assign x = a and b %}{{ x }}", "a" => true, "b" => true)
    assert_all_modes("false", "{% assign x = a and b %}{{ x }}", "a" => true, "b" => false)
  end

  def test_boolean_or
    assert_all_modes("true", "{% assign x = a or b %}{{ x }}", "a" => false, "b" => true)
    assert_all_modes("false", "{% assign x = a or b %}{{ x }}", "a" => false, "b" => false)
  end

  def test_comparison_chained_with_boolean
    assert_all_modes("true", "{% assign x = a > 1 and b < 5 %}{{ x }}", "a" => 2, "b" => 3)
    assert_all_modes("false", "{% assign x = a > 1 and b < 5 %}{{ x }}", "a" => 0, "b" => 3)
  end

  def test_precedence_matches_if_tag
    assigns = { "a" => false, "b" => false, "c" => true }
    MODES.each do |mode|
      if_result = render_in("{% if a and b or c %}true{% else %}false{% endif %}", assigns, mode)
      assign_result = render_in("{% assign x = a and b or c %}{{ x }}", assigns, mode)
      assert_equal(if_result, assign_result, "assign/if parity in #{mode}")
      assert_equal("false", assign_result, "error_mode: #{mode}")
    end
  end

  def test_assigned_boolean_is_usable_in_if
    template = "{% assign big = n > 10 %}{% if big %}BIG{% else %}small{% endif %}"
    assert_all_modes("BIG", template, "n" => 20)
    assert_all_modes("small", template, "n" => 5)
  end

  def test_plain_value_assignment_unchanged
    assert_all_modes("Shirt", "{% assign x = product.title %}{{ x }}", "product" => { "title" => "Shirt" })
    assert_all_modes("foo", "{% assign x = values[0] %}{{ x }}", "values" => ['foo', 'bar'])
  end

  def test_filtered_assignment_unchanged
    assert_all_modes("HI", "{% assign x = a | upcase %}{{ x }}", "a" => "hi")
    assert_all_modes("a,b,c", "{% assign x = a | join: ',' %}{{ x }}", "a" => ['a', 'b', 'c'])
  end

  def test_filter_argument_containing_operator_keyword_unchanged
    assert_all_modes("x and more", "{% assign x = a | append: 'and more' %}{{ x }}", "a" => "x ")
    assert_all_modes(">y", "{% assign x = a | prepend: '>' %}{{ x }}", "a" => "y")
  end

  def test_filtered_rhs_is_never_treated_as_a_condition
    # A filter pipe means a filtered assignment: lax applies the filter to the
    # leading variable, strict/strict2 reject the shape, as before the feature.
    ["a or b | upcase", "a > b | upcase"].each do |rhs|
      assert_template_result("HI", "{% assign x = #{rhs} %}{{ x }}", { "a" => "hi" }, error_mode: :lax)

      [:strict, :strict2].each do |mode|
        assert_raises(Liquid::SyntaxError, "error_mode: #{mode}, rhs: #{rhs}") do
          Liquid::Template.parse("{% assign x = #{rhs} %}", error_mode: mode)
        end
      end
    end
  end

  def test_quoted_string_with_operator_is_not_a_condition
    assert_all_modes("a > b", "{% assign x = 'a > b' %}{{ x }}")
    assert_all_modes("cats and dogs", "{% assign x = 'cats and dogs' %}{{ x }}")
  end

  def test_variable_named_like_operator_substring_unchanged
    assert_all_modes("O1", "{% assign x = order %}{{ x }}", "order" => "O1")
    assert_all_modes("B", "{% assign x = brand %}{{ x }}", "brand" => "B")
  end

  def test_negative_number_unchanged
    assert_all_modes("-5", "{% assign x = -5 %}{{ x }}")
  end

  def test_lax_incomplete_expression_keeps_tolerant_behaviour
    # A trailing, operand-less operator is ignored and the left value assigned.
    assert_template_result("false", "{% assign foo = false > %}{{ foo }}", error_mode: :lax)
    assert_template_result("false", "{% assign foo = false < %}{{ foo }}", error_mode: :lax)
  end

  def test_lax_comparison_now_assigns_boolean
    # Previously assigned `a`; now assigns the comparison result.
    assert_template_result("true", "{% assign x = a > b %}{{ x }}", { "a" => 5, "b" => 1 }, error_mode: :lax)
  end

  def test_parse_tree_visitor_exposes_condition_for_condition_assignment
    template = Liquid::Template.parse("{% assign x = a > b %}", error_mode: :strict2)
    from = template.root.nodelist.first.from
    assert_instance_of(Liquid::ConditionalExpression, from)
    assert_instance_of(Liquid::Condition, from.condition)

    visitor = Liquid::ParseTreeVisitor.for(template.root.nodelist.first)
    visitor.add_callback_for(Liquid::VariableLookup) { |node, _ctx| node.name }
    names = visitor.visit.flatten.compact
    assert_includes(names, "a")
    assert_includes(names, "b")
  end

  def test_parse_tree_visitor_exposes_variable_for_plain_assignment
    template = Liquid::Template.parse("{% assign x = product.title %}", error_mode: :strict2)
    assert_instance_of(Liquid::Variable, template.root.nodelist.first.from)
  end

  private

  def assert_all_modes(expected, template, assigns = {})
    MODES.each do |mode|
      assert_template_result(expected, template, assigns, error_mode: mode, message: "error_mode: #{mode}")
    end
  end

  def render_in(template, assigns, mode)
    Liquid::Template.parse(template, error_mode: mode).render(assigns)
  end
end
