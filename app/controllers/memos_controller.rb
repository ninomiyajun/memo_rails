class MemosController < ApplicationController
  before_action :find_memo, only: [ :show, :edit, :delete_confirmation ]
  rescue_from ActiveRecord::RecordNotFound, with: :render_memo_not_found

  def index
    @memos = Memo.order(created_at: :desc, id: :desc).to_a
  end

  def show
  end

  def new
    @memo = Memo.new
  end

  def edit
  end

  def create
    @memo = Memo.new(memo_params)

    if @memo.save
      redirect_to @memo, status: :see_other
    else
      render :new, status: :unprocessable_content
    end
  end

  def update
    saved = Memo.transaction do
      @memo = Memo.lock.find(params.expect(:id))
      @memo.update(memo_params)
    end

    if saved
      redirect_to @memo, status: :see_other
    else
      render :edit, status: :unprocessable_content
    end
  end

  def delete_confirmation
  end

  def destroy
    Memo.transaction do
      Memo.lock.find(params.expect(:id)).destroy!
    end

    redirect_to memos_path, status: :see_other
  end

  private

  def memo_params
    params.expect(memo: [ :title, :body ])
  end

  def find_memo
    @memo = Memo.find(params.expect(:id))
  end

  def render_memo_not_found
    render :not_found, status: :not_found
  end
end
