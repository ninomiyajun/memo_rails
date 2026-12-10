require "test_helper"

class MemosTest < ActionDispatch::IntegrationTest
  setup do
    @previous_forgery_protection = MemosController.allow_forgery_protection
    MemosController.allow_forgery_protection = true
  end

  teardown do
    MemosController.allow_forgery_protection = @previous_forgery_protection
  end

  test "both list entries show the empty state and the new form has optional body" do
    [ root_path, memos_path ].each do |path|
      get path

      assert_response :ok
      assert_select "h1", text: "メモ一覧"
      assert_select ".empty-list", text: "メモはまだありません。"
      assert_select "a[href='#{new_memo_path}']", text: /新規作成/
    end

    new_form = read_form(new_memo_path, action: memos_path)

    assert_select "form[novalidate]"
    assert_select "label[for=memo_title]", text: /必須/
    assert_select "textarea#memo_title[required]"
    assert_select "label[for=memo_body]", text: /任意/
    assert_select "textarea#memo_body[required]", count: 0
    assert_predicate new_form.fetch("authenticity_token"), :present?
  end

  test "creation preserves retained values, escapes markup and returns a stable detail URL" do
    title = "  メモ📚#{'あ' * 200}</title>  "
    body = "牛乳\n<script>卵</script>\n#{'長' * 12_000}  "
    submission = read_form(new_memo_path, action: memos_path)

    assert_difference "Memo.count", 1 do
      post memos_path, params: submission.merge(memo: {
        title: title, body: body, id: 0, created_at: "2000-01-01", updated_at: "2000-01-01"
      })
    end

    memo = Memo.order(:id).last

    assert_equal title, memo.title
    assert_equal body, memo.body
    assert_operator memo.id, :>, 0
    assert_operator memo.created_at.year, :>, 2000
    assert_operator memo.updated_at.year, :>, 2000
    assert_see_other memo_path(memo)
    follow_redirect!

    assert_response :ok
    assert_select "h1.memo-title" do |nodes|
      assert_equal title, nodes.first.text
    end
    assert_select "title" do |nodes|
      assert_equal "#{title} | Solo note", nodes.first.text
    end
    assert_select ".memo-body" do |nodes|
      assert_equal body, nodes.first.text
    end
    assert_select "script", count: 0
    get memo_path(memo)

    assert_response :ok
    assert_equal 1, Memo.count
  end

  test "creation accepts empty and omitted body" do
    submission = read_form(new_memo_path, action: memos_path)
    post memos_path, params: submission.merge(memo: { title: "入力欄を空にしたメモ", body: "" })
    empty = Memo.find_by!(title: "入力欄を空にしたメモ")

    assert_equal "", empty.body
    assert_see_other memo_path(empty)
    follow_redirect!

    assert_select ".memo-body", count: 0

    post memos_path, params: submission.merge(memo: { title: "本文を送信しなかったメモ" })
    omitted = Memo.find_by!(title: "本文を送信しなかったメモ")

    assert_nil omitted.body
    assert_see_other memo_path(omitted)
    follow_redirect!

    assert_select ".memo-body", count: 0
  end

  test "listing uses creation time then id and editing leaves the order unchanged" do
    oldest_at = 2.days.ago.change(usec: 0)
    newest_at = 1.day.ago.change(usec: 0)
    newer = Memo.create!(title: "新しいメモ", created_at: newest_at)
    newest = Memo.create!(title: "同時刻のメモ", created_at: newest_at)
    oldest = Memo.create!(title: "古いメモ", body: "変更前\nの本文", created_at: oldest_at, updated_at: oldest_at)

    get memos_path

    assert_list_order newest, newer, oldest

    submission = read_form(edit_memo_path(oldest), action: memo_path(oldest), override: "patch")

    assert_textarea "memo_title", oldest.title
    assert_textarea "memo_body", oldest.body
    assert_select ".form-actions a[href='#{memo_path(oldest)}']", text: "取り消す"
    assert_no_changes -> { oldest.reload.attributes } do
      get memo_path(oldest)

      assert_response :ok
    end

    post memo_path(oldest), params: submission.merge(memo: { title: "編集したメモ", body: "" })

    assert_see_other memo_path(oldest)
    assert_equal "編集したメモ", oldest.reload.title
    assert_equal "", oldest.body
    assert_equal oldest_at, oldest.created_at
    assert_operator oldest.updated_at, :>, oldest_at
    follow_redirect!

    assert_select "h1", text: "編集したメモ"
    assert_select ".memo-body", count: 0
    get memos_path

    assert_list_order newest, newer, oldest
  end

  test "blank titles preserve both fields and keep persisted rows unchanged" do
    memo = Memo.create!(title: "保存済み", body: "既存の本文")
    new_submission = read_form(new_memo_path, action: memos_path)
    edit_submission = read_form(edit_memo_path(memo), action: memo_path(memo), override: "patch")
    attempted_body = "  牛乳\n卵  "

    assert_no_changes -> { Memo.order(:id).map(&:attributes) } do
      [ "", " ", "　", "\t", "\n", " \t\n　" ].each do |title|
        form_params = { memo: { title: title, body: attempted_body } }

        post memos_path, params: new_submission.merge(form_params)

        assert_invalid_form "メモを作成", title, attempted_body

        post memo_path(memo), params: edit_submission.merge(form_params)

        assert_invalid_form "メモを編集", title, attempted_body
      end
    end

    post memos_path, params: new_submission.merge(memo: { title: "修正した新規メモ", body: attempted_body })

    assert_see_other memo_path(Memo.find_by!(title: "修正した新規メモ"))

    post memo_path(memo), params: edit_submission.merge(memo: { title: "修正した既存メモ", body: attempted_body })

    assert_see_other memo_path(memo)
    assert_equal attempted_body, memo.reload.body
  end

  test "delete confirmation is read only and deleting leaves old URLs unavailable" do
    target = Memo.create!(title: "削除対象", body: "対象の本文")
    kept = Memo.create!(title: "残すメモ", body: "対照の本文")
    edit_submission = read_form(edit_memo_path(target), action: memo_path(target), override: "patch")

    assert_no_changes -> { target.reload.attributes } do
      get memo_path(target)

      assert_select "a[href='#{delete_confirmation_memo_path(target)}']", text: "削除する"
      @delete_submission = read_form(delete_confirmation_memo_path(target), action: memo_path(target), override: "delete")

      assert_select "#delete_target", text: target.title
      assert_select "a[href='#{memo_path(target)}'][autofocus]", text: "取り消す"
      get memo_path(target)

      assert_response :ok
    end

    assert_difference "Memo.count", -1 do
      post memo_path(target), params: @delete_submission
    end
    assert_see_other memos_path
    follow_redirect!

    assert_list_order kept

    assert_no_changes -> { Memo.order(:id).map(&:attributes) } do
      [ memo_path(target), edit_memo_path(target), delete_confirmation_memo_path(target) ].each do |path|
        get path

        assert_missing_memo
      end
      post memo_path(target), params: edit_submission.merge(memo: { title: "書き戻し" })

      assert_missing_memo
      post memo_path(target), params: @delete_submission

      assert_missing_memo
    end

    assert_nil Memo.find_by(id: target.id)
    assert_equal "対照の本文", kept.reload.body
  end

  test "every write rejects a tokenless form before touching the database" do
    memo = Memo.create!(title: "保存済み", body: "既存の本文")
    read_form(new_memo_path, action: memos_path)
    update_submission = read_form(edit_memo_path(memo), action: memo_path(memo), override: "patch")
    delete_submission = read_form(delete_confirmation_memo_path(memo), action: memo_path(memo), override: "delete")

    assert_no_changes -> { Memo.order(:id).map(&:attributes) } do
      assert_forgery_rejected memos_path, memo: { title: "新規偽造" }
      assert_forgery_rejected memo_path(memo), update_submission.except("authenticity_token").merge(memo: { title: "更新偽造" })
      assert_forgery_rejected memo_path(memo), delete_submission.except("authenticity_token")
    end
  end

  private

  def read_form(path, action:, override: nil)
    get path

    assert_response :ok
    assert_select "form[action='#{action}'][method=post]", count: 1
    token = css_select("form input[name=authenticity_token]").first&.[]("value")

    assert_predicate token, :present?

    method = css_select("form input[name=_method]").first&.[]("value")
    if override
      assert_equal override, method
    else
      assert_nil method
    end

    params = { "authenticity_token" => token }
    params["_method"] = method if method
    params
  end

  def assert_see_other(path)
    assert_response :see_other
    assert_redirected_to path
  end

  def assert_list_order(*memos)
    assert_response :ok
    links = css_select(".memo-list .memo-row")

    assert_equal(memos.map { |memo| memo_path(memo) }, links.pluck("href"))
    assert_equal(memos.map(&:title), links.map { |link| link.at_css("span").text })
  end

  def assert_invalid_form(heading, title, body)
    assert_response :unprocessable_content
    assert_select "h1", text: heading
    assert_select "textarea#memo_title[aria-invalid=true][aria-describedby=memo_title_error]"
    assert_select "#memo_title_error", text: "タイトルを入力してください。"
    assert_textarea "memo_title", title
    assert_textarea "memo_body", body
  end

  def assert_textarea(id, value)
    content = response.body[/<textarea\b[^>]*\bid="#{id}"[^>]*>(.*?)<\/textarea>/m, 1]

    assert_equal "\n#{value}", CGI.unescapeHTML(content.to_s)
  end

  def assert_missing_memo
    assert_response :not_found
    assert_select "h1", text: "メモが見つかりません"
    assert_select ".missing-memo a[href='#{memos_path}']", text: "メモ一覧に戻る"
  end

  def assert_forgery_rejected(path, params)
    env_config = Rails.application.env_config
    detailed_exceptions = env_config.fetch("action_dispatch.show_detailed_exceptions")
    # Let ShowExceptions handle the response and record the exception.
    env_config["action_dispatch.show_detailed_exceptions"] = false

    post path, params: params

    assert_response :unprocessable_content
    assert_instance_of ActionController::InvalidAuthenticityToken, request.env["action_dispatch.exception"]
  ensure
    env_config["action_dispatch.show_detailed_exceptions"] = detailed_exceptions
  end
end
