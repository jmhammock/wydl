defmodule WydlmWeb.Router do
  use WydlmWeb, :router

  import WydlmWeb.UserAuth

  pipeline :browser do
    plug :accepts, ["html"]
    plug :fetch_session
    plug :fetch_live_flash
    plug WydlmWeb.Plugs.Visitor
    plug :put_root_layout, html: {WydlmWeb.Layouts, :root}
    plug :protect_from_forgery
    plug :put_secure_browser_headers
    plug :fetch_current_scope_for_user
  end

  pipeline :api do
    plug :accepts, ["json"]
  end

  scope "/", WydlmWeb do
    pipe_through :browser

    live "/", QuizLive, :index
    get "/health", PageController, :health

    # Invite links may be opened by people who don't have an account yet, so
    # this route must be public. The controller redirects to log in or
    # register when there's no signed-in user.
    get "/family/invites/:token", FamilyInviteController, :accept
  end

  # Enable LiveDashboard in development
  if Application.compile_env(:wydlm, :dev_routes) do
    import Phoenix.LiveDashboard.Router

    scope "/dev" do
      pipe_through :browser

      live_dashboard "/dashboard", metrics: WydlmWeb.Telemetry
      forward "/mailbox", Plug.Swoosh.MailboxPreview
    end
  end

  ## Authentication routes

  scope "/", WydlmWeb do
    pipe_through [:browser, :require_authenticated_user]

    live_session :require_authenticated_user,
      on_mount: [{WydlmWeb.UserAuth, :require_authenticated}] do
      live "/users/settings", UserLive.Settings, :edit
      live "/users/settings/confirm-email/:token", UserLive.Settings, :confirm_email
      live "/family", FamilyLive, :index
      live "/drive", DrivingTimeLive, :index
      live "/drive/log", DrivingLogLive, :index
      live "/focus-quiz/:id", FocusQuizLive, :show
    end

    post "/users/update-password", UserSessionController, :update_password
  end

  scope "/", WydlmWeb do
    pipe_through [:browser]

    live_session :current_user,
      on_mount: [{WydlmWeb.UserAuth, :mount_current_scope}] do
      live "/users/register", UserLive.Registration, :new
      live "/users/log-in", UserLive.Login, :new
      live "/users/log-in/:token", UserLive.Confirmation, :new
    end

    post "/users/log-in", UserSessionController, :create
    delete "/users/log-out", UserSessionController, :delete
  end
end
