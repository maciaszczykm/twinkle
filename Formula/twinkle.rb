class Twinkle < Formula
  desc "Menu bar switcher for Claude and Codex desktop app profiles"
  homepage "https://github.com/maciaszczykm/twinkle"
  url "https://github.com/maciaszczykm/twinkle.git",
      tag:      "v1.0.0",
      revision: "0338b0fdc4b0815a46019bc6d47da10f5f572bb5"
  license "MIT"
  head "https://github.com/maciaszczykm/twinkle.git", branch: "main"

  # Built from source with the Swift that comes with the Command Line Tools, so that the app is
  # made on the Mac that runs it and needs no notarized download.
  depends_on macos: :sonoma

  def install
    system "./build.sh", prefix
    bin.install_symlink prefix/"Twinkle.app/Contents/MacOS/Twinkle" => "twinkle"
  end

  # `brew services start twinkle` opens Twinkle now and at every login.
  service do
    run opt_prefix/"Twinkle.app/Contents/MacOS/Twinkle"
    keep_alive false
    process_type :interactive
  end

  def caveats
    <<~EOS
      Twinkle is a menu bar app. To open it now and at every login:
        brew services start twinkle

      To open it once:
        open #{opt_prefix}/Twinkle.app

      Use `brew services` rather than the "Open at login" switch in Twinkle's settings:
      the switch remembers this version's folder, which an upgrade replaces.

      For zsh completion of the `twinkle` command, add to ~/.zshrc after compinit:
        (( $+commands[twinkle] )) && eval "$(twinkle shell-init)"
    EOS
  end

  test do
    assert_match "_twinkle", shell_output("#{bin}/twinkle shell-init")
    assert_path_exists prefix/"Twinkle.app/Contents/Info.plist"
  end
end
