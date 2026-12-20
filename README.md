# MiniDashboard

Make sure to copy `default.env` to `.env` and set your variables.

- `SECRET_KEY_BASE` is mandatory for production runtime configuration.
- Phoenix uses the key to sign data handed to the browser - LiveView needs it to work

To start your Phoenix server:

- Run `mix setup` to install and setup dependencies
- Start Phoenix endpoint with `mix phx.server` or inside IEx with `iex -S mix phx.server`

Now you can visit `localhost:<PORT>` (the `PORT` set in `.env`, e.g. [`localhost:4000`](http://localhost:4000)) from your browser.

## Tool Versions

`.tool-versions` can be used with asdf to install the plugins.

Just run `asdf install` with no other arguments in the parent directory.

Learn more about asdf at: [`https://asdf-vm.com/`](https://asdf-vm.com/)

# Docker

You can run the dockerized application by using `docker compose up --build -d`

or rebuild the image with `docker compose build --pull && docker compose up -d` if changes were made.

Now you can visit `localhost:<PORT>` (the `PORT` set in `.env`, e.g. [`localhost:4000`](http://localhost:4000)) from your browser.

## Learn more

- Official website: https://www.phoenixframework.org/
- Guides: https://hexdocs.pm/phoenix/overview.html
- Docs: https://hexdocs.pm/phoenix
- Forum: https://elixirforum.com/c/phoenix-forum
- Source: https://github.com/phoenixframework/phoenix
