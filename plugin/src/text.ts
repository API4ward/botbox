// All words of the panel, in English and Chinese. Orca's language decides; any other language gets English.
import type { NoteCode, Found } from './protocol.ts'
import type { Why } from './files.ts'
import type { Kind } from './secrets.ts'

const plural = (n: number, one: string, many = one + 's'): string => `${n.toLocaleString('en')} ${n === 1 ? one : many}`
const en = {
  comma: ', ', and: ', ', step: (n: number) => `Step ${n} of 3`, back: 'Back', next: 'Next', again: 'Check again', retry: 'Try again', loading: 'Reading the bots', working: 'Reading the files', packing: 'Packing',
  bots: 'Choose bots', botsHint: 'Bots that work together belong in one package.', noBots: 'No bots here', noBotsHint: 'Make a bot in Orca first.',
  partial: 'Orca did not answer, so the models of the bots are unknown. The package will use the default models.',
  mentions: (by: string, name: string, file: string) => `${by} mentions ${name} in ${file}.`, add: (name: string) => `Add ${name}`,
  code: 'Choose code', codeHint: 'Folders that the bots mention. Files in .gitignore, node_modules and builds stay here.', noCode: 'No folders found. The bots can go without code, or add one below.',
  addFolder: 'Add a folder', addFolderPlace: '~/code/my-project', addButton: 'Add', memoryOnly: 'Only mentioned in memory, so not ticked.',
  files: (n: number) => plural(n, 'file'), dirty: (n: number) => plural(n, 'uncommitted change') + ', included',
  found: (f: Found) => f.where === 'you' ? 'added by you' : f.where === 'memory' ? `memory of ${f.bot}` : f.where === 'orca' ? `workspace of ${f.bot} in Orca` : `${f.file} of ${f.bot}`, foundIn: (s: string) => `Found in: ${s}`, more: (n: number) => `and ${n} more`,
  refused: { missing: 'There is no such folder.', 'not-a-folder': 'That is a file. Give its folder.', system: 'That is a folder of the system.', 'too-broad': 'That folder is too large a part of this computer. Give the folder of one project.', orca: 'That folder belongs to Orca. Choose the bot instead.' },
  review: 'Review and export', name: 'Name', nameHint: 'a-z, 0-9 and -, starting with a letter', badName: 'Use a-z, 0-9 and -, starting with a letter, at most 31 characters.', about: 'Description', contents: 'In the package', total: (size: string) => `${size} before compression`,
  model: (agent: string, model: string) => model ? `${agent}, ${model}` : `${agent}, default model`, folderIn: (name: string) => `in the project: ~/project/${name}`, biggest: 'Large files', noGit: 'not a git repository',
  notesTitle: 'Good to know', secrets: 'Possible secrets', secretsHint: 'These files have text that looks like a key or a password. Decide for each one. Or remove the text and check again.', line: (l: number[]) => `line ${l.slice(0, 8).join(', ')}${l.length > 8 ? ', …' : ''}`,
  kinds: { key: 'a key', 'private-key': 'a private key', password: 'a password', 'login-in-address': 'a login in an address', 'env-value': 'a value from .env or a tool' } as Record<Kind, string>, drop: 'Leave out', keep: 'Include anyway', dropAll: 'Leave out all', undecided: (n: number) => `Decide about ${plural(n, 'file')} above first.`,
  needs: 'Values to fill in', needsHint: 'Names only. Whoever imports the package fills in the values. A default goes into the package as you write it, so never put a secret there.', needFor: 'What it is', needDefault: 'Default (optional)', needOff: 'Not needed', needOn: 'Needed', needFrom: (f: string) => `from ${f}`,
  locals: 'Paths of this computer', localsHint: 'These will not work on another computer. Paths to the code in this package were changed already.',
  left: 'Left out', leftHint: 'These stay on this computer.', leftCount: (n: number) => plural(n, 'entry', 'entries'),
  why: { secret: 'key or login', env: 'values; only the names go along', built: 'installed or built, made again', ignored: 'in .gitignore', orca: 'memory, or made by Orca', link: 'link to something outside', special: 'not a file', unreadable: 'cannot be read', chosen: 'your choice' } as Record<Why, string>,
  run: 'How it runs', runHint: 'Optional.', start: 'Start command', startPlace: 'python3 server.py', startHint: 'Runs at every start of the project, for a service.', startIn: 'In folder', ports: 'Ports', portsPlace: '8900', portsHint: 'Ports that the service uses in the project, separated by commas.', badPorts: 'Use different numbers from 1024 to 65535.',
  init: 'init.sh', initHint: 'Runs once at the import. Lines with # are guesses.', docker: 'Dockerfile', dockerHint: 'System software. Keep FROM botbox.',
  out: 'Save as', export: 'Export', exists: (f: string) => `${f} exists already.`, replace: 'Replace it',
  done: 'Exported', saved: 'File', command: 'The other person runs, in the folder of botbox', envHint: 'env.yaml holds the values. The import shows what to fill in.', logins: (a: string) => `They also need a login for ${a}: ./box login`, schedules: 'Scheduled tasks are not in the package. Set them up again after the import.', trust: 'Look into the file before you share it widely.', another: 'Export another',
  notes: {
    agent: (a: string, b = '') => `${a} uses ${b}, which botbox does not have. It will use opencode with its default model.`, name: (a: string, b = '') => `The name ${a} is too long and becomes ${b}.`,
    'sign-in': (a: string, b = '') => `Orca in a botbox project cannot keep a sign-in, so these tools of ${a} will not work there: ${b}.`, headers: (a: string, b = '') => `Tools that send a key with each request: ${a}. A small program in the package, ${b}, adds it.`,
    conflict: (a: string) => `${a} has different values in different places. In the project it can have only one.`, 'need-name': (a: string) => `botbox cannot take a value with the name ${a}.`, unparsed: (a: string) => `${a} could not be read, so it stays out.`, unchecked: (a: string) => `${a} is too large to look for secrets.`, renamed: (a: string, b = '') => `The folder ${a} is called ${b} in the package.`
  } as Record<NoteCode, (a: string, b?: string) => string>,
  failed: (code: string, detail: string): string => ({ 'too-many-files': `Too many files in ${detail}. Choose a smaller folder.`, 'git-failed': `git could not read ${detail}.`, 'empty-folder': `Nothing is left to pack in ${detail}.`, changed: `${detail} changed while it was packed. Try again.`, 'no-out-folder': `There is no folder ${detail}.`, 'bad-out': 'Give a file with its full path to save to.', 'bad-dockerfile': 'The Dockerfile must begin with FROM botbox, and that must be its last FROM.', 'bad-ports': 'Use different ports from 1024 to 65535.', 'bad-name': 'The name is not usable.', 'secret-in-settings': 'The name, description, defaults or Dockerfile hold a possible secret. Remove it.', 'no-bots': 'The bots are gone. Choose again.', ENOSPC: 'The disk is full.', EACCES: 'That place cannot be written to.', stopped: 'Stopped.' } as Record<string, string>)[code] ?? `It did not work: ${detail || code}`
}
type Words = typeof en
const zh: Words = {
  comma: '，', and: '、', step: (n) => `第 ${n} 步，共 3 步`, back: '上一步', next: '下一步', again: '重新检查', retry: '重试', loading: '正在读取 bot', working: '正在读取文件', packing: '正在打包',
  bots: '选择 bot', botsHint: '一起工作的 bot 放在同一个包里。', noBots: '这里没有 bot', noBotsHint: '先在 Orca 里建一个 bot。',
  partial: 'Orca 没有回答，不知道这些 bot 用什么模型，包里会用默认模型。',
  mentions: (by, name, file) => `${by} 在 ${file} 里提到了 ${name}。`, add: (name) => `加上 ${name}`,
  code: '选择代码', codeHint: 'bot 提到的文件夹。.gitignore 里的文件、node_modules 和编译结果不带。', noCode: '没有找到文件夹。可以不带代码，也可以在下面自己加。',
  addFolder: '加一个文件夹', addFolderPlace: '~/code/my-project', addButton: '添加', memoryOnly: '只在记忆里提到，所以没有勾选。',
  files: (n) => `${n.toLocaleString('en')} 个文件`, dirty: (n) => `${n} 处没提交的改动，也会带上`,
  found: (f) => f.where === 'you' ? '你加的' : f.where === 'memory' ? `${f.bot} 的记忆` : f.where === 'orca' ? `${f.bot} 在 Orca 里的工作区` : `${f.bot} 的 ${f.file}`, foundIn: (s) => `来源：${s}`, more: (n) => `还有 ${n} 处`,
  refused: { missing: '没有这个文件夹。', 'not-a-folder': '这是一个文件，请填它所在的文件夹。', system: '这是系统的文件夹。', 'too-broad': '这个文件夹范围太大，请填某一个项目的文件夹。', orca: '这个文件夹是 Orca 的，请改为选择 bot。' },
  review: '检查并导出', name: '名字', nameHint: '用 a-z、0-9 和 -，以字母开头', badName: '用 a-z、0-9 和 -，以字母开头，最多 31 个字符。', about: '说明', contents: '包里有什么', total: (size) => `压缩前 ${size}`,
  model: (agent, model) => model ? `${agent}，${model}` : `${agent}，默认模型`, folderIn: (name) => `在项目里：~/project/${name}`, biggest: '大文件', noGit: '不是 git 仓库',
  notesTitle: '请留意', secrets: '可能是密钥的内容', secretsHint: '这些文件里有像密钥或密码的文字，请逐个决定。也可以先把文字删掉，再重新检查。', line: (l) => `第 ${l.slice(0, 8).join('、')}${l.length > 8 ? '……' : ''} 行`,
  kinds: { key: '密钥', 'private-key': '私钥', password: '密码', 'login-in-address': '网址里的登录', 'env-value': '.env 或工具设置里的值' }, drop: '不带', keep: '照样带', dropAll: '全部不带', undecided: (n) => `上面还有 ${n} 个文件要先决定。`,
  needs: '要填的值', needsHint: '只带名字，由导入的人填值。默认值会原样写进包里，不要填密钥。', needFor: '是什么', needDefault: '默认值（可以不填）', needOff: '不需要', needOn: '需要', needFrom: (f) => `来自 ${f}`,
  locals: '这台电脑上的路径', localsHint: '换一台电脑就没有这些路径。指向包里代码的路径已经改好了。',
  left: '不带的', leftHint: '这些留在这台电脑上。', leftCount: (n) => `${n} 项`,
  why: { secret: '密钥或登录', env: '只带名字，不带值', built: '安装或编译出来的，可以重新生成', ignored: '在 .gitignore 里', orca: '记忆，或 Orca 自己生成的', link: '指向外面的链接', special: '不是文件', unreadable: '读不了', chosen: '你选择不带' },
  run: '怎么运行', runHint: '可以不填。', start: '启动命令', startPlace: 'python3 server.py', startHint: '项目每次启动时运行，用来启动服务。', startIn: '在哪个文件夹', ports: '端口', portsPlace: '8900', portsHint: '服务在项目里用的端口，用逗号分开。', badPorts: '填 1024 到 65535 之间、不重复的数字。',
  init: 'init.sh', initHint: '导入时运行一次。# 开头的是没有把握的。', docker: 'Dockerfile', dockerHint: '系统软件。保留 FROM botbox。',
  out: '保存到', export: '导出', exists: (f) => `已经有 ${f}。`, replace: '替换它',
  done: '已导出', saved: '文件', command: '对方在 botbox 的文件夹里运行', envHint: 'env.yaml 里是要填的值，导入时会显示要填哪些。', logins: (a) => `对方还要有 ${a} 的登录：./box login`, schedules: '定时任务不在包里，导入后要重新设置。', trust: '公开分享以前，先看一看包里的内容。', another: '再导出一个',
  notes: {
    agent: (a, b = '') => `${a} 用的是 ${b}，botbox 里没有，会改用 opencode 的默认模型。`, name: (a, b = '') => `名字 ${a} 太长，改成 ${b}。`,
    'sign-in': (a, b = '') => `botbox 项目里的 Orca 存不了登录，${a} 的这些工具在那里用不了：${b}。`, headers: (a, b = '') => `每次请求都要带密钥的工具：${a}。包里会多一个小程序 ${b} 来加上它。`,
    conflict: (a) => `${a} 在不同地方的值不一样，而项目里只能有一个。`, 'need-name': (a) => `botbox 不能用 ${a} 这个名字。`, unparsed: (a) => `${a} 读不懂，所以不带。`, unchecked: (a) => `${a} 太大，没有检查里面有没有密钥。`, renamed: (a, b = '') => `文件夹 ${a} 在包里叫 ${b}。`
  },
  failed: (code, detail) => ({ 'too-many-files': `${detail} 里文件太多，请选小一点的文件夹。`, 'git-failed': `git 读不了 ${detail}。`, 'empty-folder': `${detail} 里没有可以打包的文件。`, changed: `打包时 ${detail} 变了，请再试一次。`, 'no-out-folder': `没有文件夹 ${detail}。`, 'bad-out': '请填完整的保存路径。', 'bad-dockerfile': 'Dockerfile 要以 FROM botbox 开头，最后一个 FROM 也要是它。', 'bad-ports': '端口要填 1024 到 65535 之间、不重复的数字。', 'bad-name': '这个名字不能用。', 'secret-in-settings': '名字、说明、默认值或 Dockerfile 里有像密钥的内容，请删掉。', 'no-bots': '选的 bot 已经不在了，请重新选。', ENOSPC: '磁盘满了。', EACCES: '那个位置不能写入。', stopped: '已停止。' } as Record<string, string>)[code] ?? `没有成功：${detail || code}`
}
export const words = (locale: string): Words => /^zh\b/i.test(locale) ? zh : en
export const size = (n: number): string => n < 1000 ? `${n} B` : n < 1e6 ? `${Math.round(n / 1e3)} KB` : n < 1e9 ? `${(n / 1e6).toFixed(n < 1e7 ? 1 : 0)} MB` : `${(n / 1e9).toFixed(1)} GB`
