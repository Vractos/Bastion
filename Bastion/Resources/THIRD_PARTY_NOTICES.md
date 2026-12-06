# Third-party notices

Bastion's own code is under the licence in `LICENSE`. This file covers third-party data that
Bastion uses but does not own.

## The Adult content preset list

The "Adult content" preset uses a list of host names made by another project.

- **Upstream project:** [StevenBlack/hosts](https://github.com/StevenBlack/hosts), variant
  `alternates/porn-only`
  ([readme](https://github.com/StevenBlack/hosts/blob/ce25ce24d6dca08fa484612091a822bc93587086/alternates/porn-only/readme.md)).
- **Upstream licence:** [MIT](https://opensource.org/license/mit)
  ([licence file](https://github.com/StevenBlack/hosts/blob/ce25ce24d6dca08fa484612091a822bc93587086/license.txt)).
- **Upstream commit:** `ce25ce24d6dca08fa484612091a822bc93587086`. The download is pinned to
  this commit, so the set of sources below is known.

### Not stored in this repository

The list is not in this repository. `scripts/update-adult-preset.sh` downloads it before you
build, and writes it to `Bastion/Resources/adult-content.txt`. That file is not committed. When
the list is present at build time, it ships inside Bastion.app, together with a copy of this
file. The installer also hands a copy to the daemon.

### Changes made by Bastion

Bastion does not use the upstream file as it is. The script:

- keeps only the host names, and drops the hosts-file addresses and comments;
- lower-cases every name;
- sorts the names and removes duplicates;
- adds a comment header that names the source and the date of the download.

The upstream project has already merged the sources below into one file and removed
duplicates before Bastion downloads it.

### Sources merged by the upstream project

The upstream readme names six sources for this variant: four under MIT and two under
CC BY 4.0.

| Source | Licence | Home page | Data file |
| --- | --- | --- | --- |
| bigdargon/hostsVN, adult extension | [MIT](https://opensource.org/license/mit) | <https://github.com/bigdargon/hostsVN> | <https://raw.githubusercontent.com/bigdargon/hostsVN/master/extensions/adult/hosts-VN> |
| brijrajparmar27/host-sources | [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/) | <https://github.com/brijrajparmar27/host-sources> | <https://raw.githubusercontent.com/brijrajparmar27/host-sources/master/Porn/hosts> |
| Clefspeare13/pornhosts | [MIT](https://opensource.org/license/mit) | <https://github.com/Clefspeare13/pornhosts> | Copy kept by the upstream project: <https://raw.githubusercontent.com/StevenBlack/hosts/ce25ce24d6dca08fa484612091a822bc93587086/extensions/porn/clefspeare13/hosts> |
| Sinfonietta/hostfiles, first list | [MIT](https://opensource.org/license/mit) | <https://github.com/Sinfonietta/hostfiles> | <https://raw.githubusercontent.com/Sinfonietta/hostfiles/master/pornography-hosts> |
| Sinfonietta/hostfiles, second list | [MIT](https://opensource.org/license/mit) | <https://github.com/Sinfonietta/hostfiles> | <https://raw.githubusercontent.com/Sinfonietta/hostfiles/master/snuff-hosts> |
| tiuxo/hosts | [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/) | <https://github.com/tiuxo/hosts> | <https://raw.githubusercontent.com/tiuxo/hosts/master/porn> |

### CC BY 4.0 attribution

The data from these two sources is used under the
[Creative Commons Attribution 4.0 International licence](https://creativecommons.org/licenses/by/4.0/):

- brijrajparmar27, [host-sources](https://github.com/brijrajparmar27/host-sources).
- tiuxo, [hosts](https://github.com/tiuxo/hosts).

The data was changed: the upstream project merged it with the other sources and removed
duplicates, and Bastion then reformatted it as described in "Changes made by Bastion".

### MIT notices

These copyright notices are copied from each project's licence file. The licence file of
Clefspeare13/pornhosts could not be read at the upstream commit above; the upstream readme
lists that source as MIT.

- Copyright © 2026 Steven Black (StevenBlack/hosts)
- Copyright (c) 2026 BigDargon (bigdargon/hostsVN)
- Copyright (c) 2016 Sinfonietta (Sinfonietta/hostfiles)

The MIT licence text below applies to each of them:

```text
The MIT License (MIT)

Permission is hereby granted, free of charge, to any person obtaining a copy of
this software and associated documentation files (the "Software"), to deal in
the Software without restriction, including without limitation the rights to
use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies
of the Software, and to permit persons to whom the Software is furnished to do
so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS
FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR
COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER
IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN
CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.
```
