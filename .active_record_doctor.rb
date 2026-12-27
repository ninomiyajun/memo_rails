# Active Record Doctor checks that the models and the database schema agree
# (bash bin/app-docker ... dbcheck, and a step of config/ci.rb).
# Every detector runs with its default settings (the gem's defaults also skip the Rails internal tables),
# except for the two ignore lists below. An ignore is allowed only in the cases of docs/adr/0001-check-entry-points.md
# (decision 7), and each one has a reason and a condition for removing it.
ActiveRecordDoctor.configure do
  # The product spec (docs/product-specs/memo.md, the row "文字数の上限") sets no fixed length limit for the first release,
  # so the long text columns have no model length validator.
  # Remove this ignore when a limit is decided. The detector accepts a column only when a length validator on the attribute
  # has a :maximum equal to the column's database limit (checked in the gem's incorrect_length_validation.rb, version 2.1.0).
  # So the decision must set both to the same value (a migration for the column limit and the validator).
  # If the ignore is kept after the limit is decided, rewrite its reason: the decided limit and the column's database limit do not match.
  detector :incorrect_length_validation,
    ignore_attributes: ["Memo.title", "Memo.body"]

  # config/application.rb requires "rails/all", which loads the models of Active Storage, Action Text and Action Mailbox.
  # The app uses none of them and has no tables for them. Narrowing the require is outside this change (TD-3 in
  # docs/exec-plans/tech-debt-tracker.md).
  # Remove each line when the app starts using that part (its table is then created by a migration, and the models are
  # checked like the others), and remove the whole list when the require is narrowed so that these models are no longer loaded.
  detector :undefined_table_references,
    ignore_models: [
      "ActionMailbox::InboundEmail",
      "ActionText::EncryptedRichText",
      "ActionText::RichText",
      "ActiveStorage::Attachment",
      "ActiveStorage::Blob",
      "ActiveStorage::VariantRecord"
    ]
end
