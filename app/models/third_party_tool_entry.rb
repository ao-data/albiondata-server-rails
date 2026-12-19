# == Schema Information
#
# Table name: third_party_tool_entries
#
#  id                           :bigint           not null, primary key
#  description                  :text(65535)
#  name                         :string(255)      not null
#  position                     :integer          default(0), not null
#  url                          :string(2048)     not null
#  created_at                   :datetime         not null
#  updated_at                   :datetime         not null
#  third_party_tool_category_id :bigint           not null
#
# Indexes
#
#  index_third_party_tool_entries_on_category_and_position         (third_party_tool_category_id,position)
#  index_third_party_tool_entries_on_third_party_tool_category_id  (third_party_tool_category_id)
#
# Foreign Keys
#
#  fk_rails_...  (third_party_tool_category_id => third_party_tool_categories.id)
#
class ThirdPartyToolEntry < ApplicationRecord
  include Positionable

  belongs_to :category, class_name: "ThirdPartyToolCategory",
                        foreign_key: :third_party_tool_category_id,
                        inverse_of: :entries

  validates :name, presence: true, length: { maximum: 255 }
  validates :url, presence: true, length: { maximum: 2048 }
  validate :url_must_be_http

  # Moving an entry to another category puts it at the end of that category.
  before_update :assign_last_position, if: :third_party_tool_category_id_changed?

  private

  def position_scope
    self.class.where(third_party_tool_category_id: third_party_tool_category_id)
  end

  def url_must_be_http
    return if url.blank?

    uri = URI.parse(url)
    return if uri.is_a?(URI::HTTP) && uri.host.present?

    errors.add(:url, "must be a full http:// or https:// URL")
  rescue URI::InvalidURIError
    errors.add(:url, "is not a valid URL")
  end
end
