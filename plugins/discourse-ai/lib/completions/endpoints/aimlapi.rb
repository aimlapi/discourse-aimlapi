# frozen_string_literal: true

module DiscourseAi
  module Completions
    module Endpoints
      # AI/ML API (https://aimlapi.com) exposes an OpenAI compatible
      # chat completions API. Requests always go to the fixed AI/ML API host,
      # so the API key is never sent anywhere else, regardless of the URL
      # stored on the model.
      class Aimlapi < OpenAi
        API_URL = "https://api.aimlapi.com/v1/chat/completions"

        class << self
          def can_contact?(llm_model)
            llm_model.provider == "aimlapi"
          end

          def requires_configured_url?
            false
          end
        end

        private

        def model_uri
          @uri ||= URI(API_URL)
        end

        def prepare_payload(prompt, model_params, dialect)
          payload = super
          payload[:stream_options] = { include_usage: true } if payload[:stream]
          payload
        end
      end
    end
  end
end
