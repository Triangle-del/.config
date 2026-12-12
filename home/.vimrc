" --- encoding / core ---
set encoding=utf-8
set termguicolors
set noswapfile
set background="dark"

" --- UI / behavior ---
set number
set relativenumber
set numberwidth=4
set signcolumn=yes
set title
set more
set belloff=all
set pumheight=10
set omnifunc=syntaxcomplete#Complete
set path=.,**
set guicursor=n-v-c:block,i:ver25,r:hor20

" --- tabs / indent ---
set tabstop=4
set shiftwidth=4
set softtabstop=4
set expandtab
set autoindent
set smartindent
set breakindent

" --- search ---
set ignorecase
set smartcase
set incsearch
set nohlsearch

" --- scrolling ---
set scrolloff=8
set sidescrolloff=8

" --- timing ---
set updatetime=200
set timeoutlen=150

" --- misc ---
set whichwrap+=<,>,[,],h,l
set iskeyword+=-
set completeopt=menuone,longest,popup
set complete=.,w,b,u,t
set grepprg=rg\ --vimgrep\ --smart-case\ --hidden
set grepformat=%f:%l:%c:%m
set wildmenu
set wildmode=longest:full,full
set clipboard=unnamed

" --- netrw ---
let g:netrw_banner = 0
let g:netrw_altv = 1
let g:netrw_winsize = 25

" --- leader ---
let mapleader=" "
let maplocalleader="\\"

nnoremap <leader>f :find<Space>
nnoremap <leader>fg :grep<Space>
nnoremap <leader>fw :grep <C-R><C-W><CR>:copen<CR>
command! -nargs=1 Ngrep vimgrep <args> **
nnoremap <leader>[ :Ngrep<Space>
nnoremap <leader>fb :ls<CR>:buffer<Space>
nnoremap <leader>h :h<Space>
nnoremap <leader>e :Lexplore<CR>

" --- basic mappings ---
nnoremap <leader>w :write<CR>
nnoremap <leader>q :quit<CR>
nnoremap <leader>wq :xa<CR>
nnoremap <leader>n :norm<Space>
vnoremap <leader>n :norm<Space>
xnoremap <leader>n :norm<Space>
nnoremap <leader>lf :let v=winsaveview()<Bar>keepjumps %s/\s\+$//e<Bar>keepjumps %s/\n\+\%$//e<Bar>call winrestview(v)<CR>
nnoremap ]b :bn<CR>
nnoremap [b :bp<CR>
nnoremap <leader>bf :bw!<CR>
"inoremap ( ()<Left>
"inoremap [ []<Left>
"inoremap { {}<Left>
inoremap <expr> ) strpart(getline('.'), col('.')-1, 1) == ")" ? "\<Right>" : ")"
inoremap <expr> ] strpart(getline('.'), col('.')-1, 1) == "]" ? "\<Right>" : "]"
inoremap <expr> } strpart(getline('.'), col('.')-1, 1) == "}" ? "\<Right>" : "}"

"vnoremap K :m '<-2<CR>gv=gv
"vnoremap J :m '>+1<CR>gv=gv

vnoremap <leader>y :w !xclip -selection clipboard<CR><CR>
nnoremap <leader>yy :.w !xclip -selection clipboard<CR><CR>
nnoremap <leader>p :r !xclip -o -selection clipboard<CR>
nnoremap <leader>P :-1r !xclip -o -selection clipboard<CR>
vnoremap <leader>p "_d:r !xclip -o -selection clipboard<CR>

"colorscheme desert
"colorscheme retrobox
colorscheme rosepine
highlight Normal guibg=NONE ctermbg=NONE
highlight SignColumn guibg=NONE ctermbg=NONE
