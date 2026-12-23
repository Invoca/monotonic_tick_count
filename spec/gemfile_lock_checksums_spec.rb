# frozen_string_literal: true

require "spec_helper"

# Bundler checks every downloaded .gem against the Gemfile.lock CHECKSUMS section, so a gem that was swapped on a
# gem server fails the install. Git gems have no .gem file to check, so they are held to an exact commit instead.
RSpec.describe "Gemfile.lock integrity" do
  let(:lockfile_lines) { File.readlines(File.expand_path("../Gemfile.lock", __dir__), chomp: true, encoding: "UTF-8") }

  # Section bodies keyed by heading (GIT, GEM, CHECKSUMS, ...). Each GIT and GEM block is a separate entry.
  def sections(heading)
    blocks = lockfile_lines.slice_before { |line| !line.empty? && !line.start_with?(" ") }
    blocks.select { |block| block.first == heading }.map { |block| block.drop(1).reject(&:empty?) }
  end

  def setting(block, name)
    block.find { |line| line.start_with?("  #{name}: ") }&.delete_prefix("  #{name}: ")
  end

  # "    name (version)" lines directly under specs:, without their dependency lines.
  def gem_server_specs
    sections("GEM").flat_map do |block|
      block.select { |line| line.start_with?("    ") && !line.start_with?("     ") }.map(&:strip)
    end
  end

  # "name (version)" => sha256 hex digest; entries without a digest (path and git gems) map to nil.
  def checksums
    sections("CHECKSUMS").flatten.to_h { |line| line.strip.split(" sha256=", 2).values_at(0, 1) }
  end

  it "records a sha256 checksum for every gem downloaded from a gem server" do
    expect(gem_server_specs).not_to be_empty
    expect(gem_server_specs.reject { |full_name| checksums[full_name]&.match?(/\A\h{64}\z/) }).to be_empty
  end

  # There are no git gems today; this keeps any future one pinned to the full commit it is locked to.
  it "pins every git gem to the full commit it is locked to, not a branch, tag or short SHA" do
    git_sources = sections("GIT").to_h { |block| [setting(block, "remote"), [setting(block, "ref"), setting(block, "revision")]] }

    expect(git_sources.reject { |_remote, (ref, revision)| ref == revision && ref&.match?(/\A\h{40}\z/) }).to be_empty
  end
end
