# frozen_string_literal: true

module Pundit
  module Plus
    # Extend in a policy class to declare its predicates one line each.
    # A policy that uses `able_to:` defines `actor`, which answers `can?`.
    module Permits
      def permits(*predicates, **condition)
        body = permits_body(predicates, condition)
        condition = condition.transform_values(&:freeze).freeze
        predicates.each do |predicate|
          own_abilities[predicate] = condition
          declared_predicates.define_method(predicate, &body)
        end
      end

      def declared_abilities
        inherited_abilities.merge(own_abilities).freeze
      end

      private

      def permits_body(predicates, condition)
        case condition
        in {able_to: [verb, subject], **nil}
          -> { actor.can?(verb, subject) }
        in {when: Symbol => predicate, **nil} if predicates.include?(predicate)
          raise ArgumentError, "permits #{predicate} cannot answer with itself"
        in {when: Symbol => predicate, **nil}
          -> { send(predicate) }
        else
          raise ArgumentError, "permits takes able_to: [verb, subject] or when: :predicate"
        end
      end

      def own_abilities
        @own_abilities ||= {}
      end

      def inherited_abilities
        superclass.respond_to?(:declared_abilities) ? superclass.declared_abilities : {}
      end

      # Included rather than defined on the class, so a def in the class wins.
      def declared_predicates
        @declared_predicates ||= Module.new.tap { |mod| include mod }
      end
    end
  end
end
