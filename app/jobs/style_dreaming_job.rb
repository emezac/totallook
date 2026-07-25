# frozen_string_literal: true

# Nightly brand-pattern consolidation.
#
# v0.1 did this by hand: load 100 recent memories, concatenate them into one
# prompt, ask for "2 trends", and memorize the answer. That was a summary, not a
# consolidation — the source observations stayed active forever and nothing was
# clustered.
#
# v2 delegates to the kernel processor, which clusters semantically, supersedes
# the sources non-destructively (so a bad cycle can be rolled back) and embeds
# the whole window in one batched DashScope call instead of one per memory.
class StyleDreamingJob < ApplicationJob
  queue_as :default

  def perform(account_id = nil, dry_run: false)
    accounts = account_id ? Account.where(id: account_id) : Account.all

    accounts.find_each do |account|
      ActsAsTenant.with_tenant(account) do
        consolidate_for(account, dry_run: dry_run)
      end
    end
  end

  def consolidate_for(account, dry_run: false)
    context = Agentkit::Context.new(account: account)

    trace = Agentkit::Cognition.run(
      :dreaming,
      context: context,
      dry_run: dry_run,
      trigger: :cron,
      scope: { account_id: account.id, since: 7.days.ago },
      min_cluster: 2
    )

    Rails.logger.info(
      "[StyleDreaming] #{account.slug}: #{trace.status} " \
      "clusters=#{trace.meta[:clusters]} insights=#{trace.meta[:insights]}"
    )
    trace
  end
end
