# == Schema Information
#
# Table name: third_party_tool_categories
#
#  id         :bigint           not null, primary key
#  name       :string(255)      not null
#  position   :integer          default(0), not null
#  created_at :datetime         not null
#  updated_at :datetime         not null
#
# Indexes
#
#  index_third_party_tool_categories_on_name      (name) UNIQUE
#  index_third_party_tool_categories_on_position  (position)
#
class ThirdPartyToolCategory < ApplicationRecord
  include Positionable

  has_many :entries, -> { ordered },
           class_name: "ThirdPartyToolEntry",
           inverse_of: :category,
           dependent: :restrict_with_error

  validates :name, presence: true, length: { maximum: 255 }, uniqueness: { case_sensitive: false }

  private

  def position_scope
    self.class.all
  end
end
