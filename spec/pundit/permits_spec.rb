# frozen_string_literal: true

require "spec_helper"

RSpec.describe Pundit::Plus::Permits do
  let(:actor) { double("actor") }
  let(:base_policy) do
    Class.new do
      extend Pundit::Plus::Permits

      attr_reader :actor, :record

      def initialize(actor, record)
        @actor = actor
        @record = record
      end
    end
  end
  let(:policy_class) do
    Class.new(base_policy) do
      permits :index?, :show?, able_to: [:read, :posts]
      permits :create?, able_to: [:create, :posts]
      permits :update?, :destroy?, when: :author?

      private

      def author?
        record == :mine
      end
    end
  end

  describe ".permits" do
    context "with able_to:" do
      it "answers each predicate with the actor's ability" do
        allow(actor).to receive(:can?).with(:read, :posts).and_return(true)
        allow(actor).to receive(:can?).with(:create, :posts).and_return(false)
        policy = policy_class.new(actor, :post)

        expect(policy.index?).to be true
        expect(policy.show?).to be true
        expect(policy.create?).to be false
      end

      it "asks an actor the policy defines privately" do
        private_actor_policy = Class.new do
          extend Pundit::Plus::Permits

          permits :index?, able_to: [:read, :posts]

          def initialize(actor)
            @actor = actor
          end

          private

          attr_reader :actor
        end
        allow(actor).to receive(:can?).with(:read, :posts).and_return(true)

        expect(private_actor_policy.new(actor).index?).to be true
      end
    end

    context "with when:" do
      it "answers each predicate by calling the named one, private included" do
        expect(policy_class.new(actor, :mine)).to have_attributes(update?: true, destroy?: true)
        expect(policy_class.new(actor, :theirs)).to have_attributes(update?: false, destroy?: false)
      end

      it "follows an override of the named predicate in a subclass" do
        child_policy = Class.new(policy_class) do
          private

          def author?
            true
          end
        end

        expect(child_policy.new(actor, :theirs).update?).to be true
      end
    end

    it "leaves a predicate the class defines by hand alone" do
      hand_written_policy = Class.new(base_policy) do
        def index?
          :before
        end

        permits :index?, :show?, when: :admin?

        def show?
          :after
        end
      end
      policy = hand_written_policy.new(actor, :post)

      expect(policy.index?).to eq :before
      expect(policy.show?).to eq :after
    end

    it "takes precedence over a predicate a parent class defines" do
      parent_policy = Class.new(base_policy) do
        def edit?
          false
        end
      end
      child_policy = Class.new(parent_policy) do
        permits :edit?, when: :anyone?

        def anyone?
          true
        end
      end

      expect(child_policy.new(actor, :post).edit?).to be true
    end

    it "requires exactly one of able_to: [verb, subject] and when: :predicate" do
      [
        {},
        {able_to: [:read, :posts], when: :author?},
        {able_to: :read},
        {able_to: [:read]},
        {when: "author?"},
        {if: :author?}
      ].each do |condition|
        expect { Class.new(base_policy) { permits :index?, **condition } }
          .to raise_error(ArgumentError, /able_to: \[verb, subject\] or when: :predicate/)
      end
    end

    it "refuses a predicate that answers with itself" do
      expect { Class.new(base_policy) { permits :index?, :show?, when: :show? } }
        .to raise_error(ArgumentError, "permits show? cannot answer with itself")
    end
  end

  describe ".declared_abilities" do
    it "records every declaration by predicate" do
      expect(policy_class.declared_abilities).to eq(
        index?: {able_to: [:read, :posts]},
        show?: {able_to: [:read, :posts]},
        create?: {able_to: [:create, :posts]},
        update?: {when: :author?},
        destroy?: {when: :author?}
      )
    end

    it "is empty for a policy that declares nothing" do
      expect(base_policy.declared_abilities).to eq({})
    end

    it "is inherited by a subclass without sharing the parent's hash" do
      child_policy = Class.new(policy_class) do
        permits :edit?, when: :author?
      end

      expect(child_policy.declared_abilities)
        .to include(index?: {able_to: [:read, :posts]}, edit?: {when: :author?})
      expect(policy_class.declared_abilities).not_to have_key(:edit?)
    end

    it "includes what a parent declares after a subclass does" do
      child_policy = Class.new(policy_class) { permits :edit?, when: :author? }
      policy_class.permits :new?, when: :author?

      expect(child_policy.declared_abilities).to include(new?: {when: :author?})
    end

    it "cannot be mutated in place" do
      abilities = policy_class.declared_abilities

      expect { abilities[:new?] = {when: :author?} }.to raise_error(FrozenError)
      expect { abilities[:index?][:when] = :author? }.to raise_error(FrozenError)
      expect { abilities[:index?][:able_to] << :drafts }.to raise_error(FrozenError)
    end
  end

  it "loads on its own, leaving Pundit unpatched" do
    lib = File.expand_path("../../lib", __dir__)
    script = <<~RUBY
      require "pundit/plus/permits"
      print [defined?(Pundit::Plus::Permits), defined?(Pundit::Plus::CustomException)].inspect
    RUBY

    output = IO.popen([RbConfig.ruby, "-I", lib, "-e", script], &:read)

    expect(output).to eq '["constant", nil]'
  end
end
