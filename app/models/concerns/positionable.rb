# Ordering helpers for records kept in a manually sorted list.
# Including classes define #position_scope, returning the relation of siblings
# the record is ordered within.
module Positionable
  extend ActiveSupport::Concern

  DIRECTIONS = %w[up down].freeze

  included do
    scope :ordered, -> { order(:position, :id) }
    before_create :assign_last_position
  end

  # Swaps this record with its neighbour in +direction+ ("up" or "down") and
  # renumbers the siblings 0..n so positions stay contiguous. Returns false when
  # the direction is invalid or the record is already at that end of the list.
  def move(direction)
    direction = direction.to_s
    return false unless DIRECTIONS.include?(direction)

    moved = self.class.transaction do
      siblings = position_scope.ordered.lock.to_a
      index = siblings.index { |s| s.id == id }
      target = index && (direction == "up" ? index - 1 : index + 1)

      if target.nil? || target.negative? || target >= siblings.size
        false
      else
        siblings[index], siblings[target] = siblings[target], siblings[index]
        siblings.each_with_index do |sibling, i|
          sibling.update_column(:position, i) unless sibling.position == i
        end
        true
      end
    end
    return false unless moved

    reload
    true
  end

  private

  def assign_last_position
    self.position = (position_scope.where.not(id: id).maximum(:position) || -1) + 1
  end
end
