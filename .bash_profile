# .bash_profile

# Get the aliases and functions
if [ -f ~/.bashrc ]; then
	. ~/.bashrc
fi

eval "$(/opt/homebrew/bin/brew shellenv)"
export PATH="/usr/local/opt/binutils/bin:$PATH"
export PATH="/opt/homebrew/opt/ffmpeg-full/bin/:$PATH"

