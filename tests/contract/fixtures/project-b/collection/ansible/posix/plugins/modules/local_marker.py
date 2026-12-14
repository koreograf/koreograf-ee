#!/usr/bin/python
# GNU General Public License v3.0+ (see COPYING or https://www.gnu.org/licenses/gpl-3.0.txt)

from __future__ import annotations

from ansible.module_utils.basic import AnsibleModule


def main():
    module = AnsibleModule(
        argument_spec=dict(marker=dict(type="str", default="cache-wins")),
        supports_check_mode=True,
    )
    module.exit_json(changed=False, marker=module.params["marker"])


if __name__ == "__main__":
    main()
