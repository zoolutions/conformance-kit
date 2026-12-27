# frozen_string_literal: true

module ConformanceKit
  module Checks
    # "runs inside a non-main Ractor": runs a capture-free block on the main
    # Ractor and inside `Ractor.new(*inputs)`, and compares the two results.
    # Ruby 4.0+ only (`Ractor#value`); skipped with a reason below.
    module RactorCanary
      NAME = "runs inside a non-main Ractor"

      class << self
        def call(inputs: [], &block)
          return Result.skip(unavailable) unless available?

          ractor = isolate(inputs, block) { |message| return Result.fail(message) }
          expected = block.call(*inputs)
          actual = ractor.value
          return Result.pass if actual == expected

          Result.fail("#{NAME}: returned #{actual.inspect} inside the Ractor " \
                      "but #{expected.inspect} on the main Ractor")
        rescue ::Ractor::RemoteError => e
          cause = e.cause || e
          Result.fail("#{NAME}: raised #{cause.class} inside the Ractor: #{cause.message}")
        end

        private

        # Yields the failure message when Ruby refuses to isolate the block.
        def isolate(inputs, block)
          ::Ractor.new(*inputs, &block) # copies the inputs before the main run can mutate them
        rescue ::Ractor::IsolationError, ::ArgumentError => e
          # Before 4.1 a capture raised ArgumentError, which has other causes too.
          raise unless e.is_a?(::Ractor::IsolationError) || e.message.include?("isolate")

          yield "#{NAME}: the block must be capture-free (pass values through inputs:): #{e.message}"
        end

        def available? = defined?(::Ractor) && ::Ractor.method_defined?(:value)

        def unavailable
          "#{NAME} needs Ruby 4.0+ (Ractor#value); running #{RUBY_ENGINE} #{RUBY_VERSION}"
        end
      end
    end
  end
end
