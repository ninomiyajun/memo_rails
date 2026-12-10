class Memo < ApplicationRecord
  validates :title, presence: { message: "タイトルを入力してください。" }
end
