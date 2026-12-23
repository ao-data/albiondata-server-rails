# == Schema Information
#
# Table name: third_party_tool_entries
#
#  id                           :bigint           not null, primary key
#  description                  :text(65535)
#  name                         :string(255)      not null
#  position                     :integer          default(0), not null
#  reviewed_at                  :datetime
#  status                       :string(16)       default("published"), not null
#  submitted_at                 :datetime
#  submitter_discord            :string(64)
#  submitter_ip                 :string(64)
#  url                          :string(2048)     not null
#  created_at                   :datetime         not null
#  updated_at                   :datetime         not null
#  third_party_tool_category_id :bigint           not null
#
# Indexes
#
#  index_third_party_tool_entries_on_category_and_position         (third_party_tool_category_id,position)
#  index_third_party_tool_entries_on_status                        (status)
#  index_third_party_tool_entries_on_third_party_tool_category_id  (third_party_tool_category_id)
#
class ThirdPartyToolEntry < ApplicationRecord
  include Positionable

  # pending:   submitted through the public form, not reviewed yet
  # published: approved and shown on the public page
  # hidden:    was published, turned off for now
  # rejected:  reviewed and declined; kept so the same site is refused if submitted again
  STATUSES = %w[pending published hidden rejected].freeze
  LISTED_STATUSES = %w[published hidden].freeze

  enum :status, STATUSES.index_with(&:itself), validate: true

  # Discord usernames: 2-32 of a-z, 0-9, "_" and "."; legacy names also have a #1234 tag.
  DISCORD_USERNAME = /\A[a-z0-9_.]{2,32}(#\d{4})?\z/i

  belongs_to :category, class_name: "ThirdPartyToolCategory",
                        foreign_key: :third_party_tool_category_id,
                        inverse_of: :entries

  scope :listed, -> { where(status: LISTED_STATUSES) }

  before_validation :normalize_submitter_discord

  validates :name, presence: true, length: { maximum: 255 }
  validates :name, format: { without: /[[:cntrl:]]/, message: "must be a single line of text" }
  validates :url, presence: true, length: { maximum: 2048 }
  validates :description, length: { maximum: 2000 }
  validate :url_must_be_http

  # Extra rules for the public submission form: entry.save(context: :submission)
  with_options on: :submission do
    validates :description, presence: true
    validates :submitter_discord, presence: true
    validates :submitter_discord, format: { with: DISCORD_USERNAME, message: "is not a valid Discord username" }, allow_blank: true
    validate :url_not_already_known
  end

  # An entry joining a category's ordered list goes to the end of it: when it
  # moves to another category, or when a submission is approved.
  before_update :assign_last_position, if: :joining_list?

  def listed?
    LISTED_STATUSES.include?(status)
  end

  # Host and path, ignoring scheme, "www.", case and a trailing slash, so
  # "https://www.Example.com/" and "http://example.com" count as the same site.
  def self.normalize_url(url)
    uri = URI.parse(url.to_s.strip)
    return nil unless uri.is_a?(URI::HTTP) && uri.host.present?

    host = uri.host.downcase.delete_prefix("www.")
    path = uri.path.to_s.chomp("/")
    query = uri.query.present? ? "?#{uri.query}" : ""
    "#{host}#{path}#{query}"
  rescue URI::InvalidURIError
    nil
  end

  private

  def position_scope
    self.class.listed.where(third_party_tool_category_id: third_party_tool_category_id)
  end

  def joining_list?
    return false unless listed?

    third_party_tool_category_id_changed? || (status_changed? && !LISTED_STATUSES.include?(status_was))
  end

  def normalize_submitter_discord
    self.submitter_discord = submitter_discord.to_s.strip.delete_prefix("@").presence
  end

  def url_must_be_http
    return if url.blank?

    uri = URI.parse(url)
    return if uri.is_a?(URI::HTTP) && uri.host.present?

    errors.add(:url, "must be a full http:// or https:// URL")
  rescue URI::InvalidURIError
    errors.add(:url, "is not a valid URL")
  end

  def url_not_already_known
    normalized = self.class.normalize_url(url)
    return if normalized.nil?

    known = self.class.where.not(id: id).pluck(:url).any? { |u| self.class.normalize_url(u) == normalized }
    errors.add(:url, "is already listed or has already been submitted") if known
  end
end
