Rails.application.routes.draw do
  concern :active_scaffold, ActiveScaffold::Routing::Basic.new(association: true)
  concern :active_scaffold_association, ActiveScaffold::Routing::Association.new

  namespace :nested_routes do
    resources :cars, only: :index
    resources :people, concerns: :active_scaffold do
      as_nested_resources :buildings, concerns: :active_scaffold
      as_nested_resources :car, controller: :cars, concerns: :active_scaffold
    end
  end

  match 'request_probe', via: %i[get post], to: ->(env) {
    status = Rack::Request.new(env).params.key?('error') ? 422 : 200
    [status, {'content-type' => 'text/plain'}, [env['HTTP_X_AS_TEST'].to_s]]
  }

  match 'request_echo', via: %i[get post], to: ->(env) {
    request = Rack::Request.new(env)
    result = {params: request.params, method: request.request_method, header: env['HTTP_X_AS_TEST']}
    [200, {'content-type' => 'application/json'}, [result.to_json]]
  }

  post 'field_update.js', to: ->(env) {
    [200, {'content-type' => 'text/javascript'}, ["window.echo = #{Rack::Request.new(env).params.to_json}"]]
  }

  get 'people/forbidden', to: 'people#forbidden'
  resources :addresses, concerns: :active_scaffold
  resources :buildings, except: :index do
    concerns :active_scaffold, except: %i[mark add_existing new_existing destroy_existing]
  end
  post 'cars/create_nested', to: 'cars#create'
  resources :cars, only: %i[index edit update destroy] do
    concerns :active_scaffold, association: false, except: [:mark]
  end
  resources :contacts do
    concerns :active_scaffold, except: [:mark]
  end
  resources :people do
    match :archive, on: :member, via: %i[get post]
    post :activate, on: :member
    post :activate_all, on: :collection
    get :refresh_row, on: :member
    concerns :active_scaffold, except: %i[mark]
  end
  resources :integration_people do
    concerns :active_scaffold, except: %i[mark]
  end
  resources :special_people, concerns: :active_scaffold
  resources :custom_action_people do
    member do
      match :rename, via: %i[get patch post]
      match :summary, via: %i[get post]
      match :activate, via: %i[get post]
      match :guarded, via: %i[get post]
      get :custom_summary
      match :custom_form, via: %i[get post]
    end
    collection do
      match :rename_all, via: %i[get post]
      post :activate_all
      post :activate
    end
  end
  resources :standalone_people, only: %i[show edit update]

  # Tabs test models
  resources :categories, concerns: :active_scaffold do
    post :rename, on: :member
    post :rename_all, on: :collection
  end
  resources :special_categories, concerns: :active_scaffold
  resources :tasks, concerns: :active_scaffold
  resources :milestones, concerns: :active_scaffold
  # tabs by belongs_to association + shared tabs with different FK column names
  resources :projects do
    concerns :active_scaffold
  end
  # tabs by a DB column with :select form_ui (uses same Project model)
  resources :projects_by_priority, controller: :projects_by_priority do
    concerns :active_scaffold
  end

  match ':controller(/:action(/:id))', :via => :any
end
