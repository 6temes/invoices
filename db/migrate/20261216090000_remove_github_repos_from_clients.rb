class RemoveGithubReposFromClients < ActiveRecord::Migration[8.1]
  def change
    remove_column :clients, :github_repos, :text
  end
end
