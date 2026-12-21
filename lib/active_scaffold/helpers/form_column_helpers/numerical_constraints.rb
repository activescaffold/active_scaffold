# frozen_string_literal: true

module ActiveScaffold
  module Helpers
    module FormColumnHelpers
      module NumericalConstraints
        def column_numerical_constraints(column, options)
          action = action_for_validation(options[:object]) if options[:object]
          constraints = column.constraints(action)
          min, max = _as_numerical_constraint_bounds(constraints)
          result = {}
          result[:min] = min unless options[:min]
          result[:max] = max unless options[:max]
          return result if options[:step] || (min && min == max)

          if constraints.integer?
            _as_add_integer_step_constraint(result, options, constraints)
          else
            scale = constraints.scale
            result[:step] = scale.to_i.positive? ? "0.#{'0' * (scale - 1)}1" : 'any'
          end
          result
        end

        def numerical_constraints_for_column(column, options)
          column_numerical_constraints(column, options).merge(options)
        end

        private

        # HTML has inclusive bounds only. Strict integer limits can be
        # represented exactly, while decimal limits remain server-validated.
        def _as_numerical_constraint_bounds(constraints)
          lower = constraints.exclusive_minimum
          upper = constraints.exclusive_maximum
          if constraints.integer?
            lower = lower.floor + 1 if lower
            upper = upper.ceil - 1 if upper
          end
          [[constraints.minimum, lower].compact.max, [constraints.maximum, upper].compact.min]
        end

        def _as_add_integer_step_constraint(result, options, constraints)
          minimum = options[:min] || result[:min]
          return unless minimum.respond_to?(:even?) && (constraints.odd? || constraints.even?)

          result[:step] = 2
          result[:min] = minimum
          result[:min] += 1 if constraints.odd? != minimum.odd?
        end
      end
    end
  end
end
