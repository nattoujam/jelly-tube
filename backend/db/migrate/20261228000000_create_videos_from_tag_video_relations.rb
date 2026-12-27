class CreateVideosFromTagVideoRelations < ActiveRecord::Migration[8.1]
  def change
    # ディレクトリ名は大文字小文字を区別し、絵文字などの4バイト文字も入るため
    create_table :videos, charset: 'utf8mb4', collation: 'utf8mb4_bin' do |t|
      t.string :title, null: false, index: { unique: true }

      t.timestamps
    end

    remove_index :tag_video_relations, [:video_title, :tag_id], unique: true
    add_column :tag_video_relations, :video_id, :bigint

    reversible do |direction|
      direction.up do
        execute <<~SQL
          INSERT INTO videos (title, created_at, updated_at)
          SELECT DISTINCT video_title, NOW(), NOW() FROM tag_video_relations
        SQL
        execute <<~SQL
          UPDATE tag_video_relations JOIN videos ON videos.title = tag_video_relations.video_title
          SET tag_video_relations.video_id = videos.id
        SQL
      end
      direction.down do
        execute <<~SQL
          UPDATE tag_video_relations JOIN videos ON videos.id = tag_video_relations.video_id
          SET tag_video_relations.video_title = videos.title
        SQL
      end
    end

    change_column_null :tag_video_relations, :video_id, false
    add_index :tag_video_relations, [:video_id, :tag_id], unique: true
    add_foreign_key :tag_video_relations, :videos
    remove_column :tag_video_relations, :video_title, :string, null: false
  end
end
