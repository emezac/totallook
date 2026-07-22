# frozen_string_literal: true

class ApplicationJob < ActiveJob::Base
  def self.perform_in(wait, *args)
    set(wait: wait).perform_later(*args)
  end
end
