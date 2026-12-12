/*
 * wifi_ps – zjistí nebo nastaví úsporný režim (power save) Wi-Fi rozhraní přes nl80211.
 *   wifi_ps wlan0          vypíše on/off
 *   wifi_ps wlan0 off|on   nastaví
 * Náhrada za `iw dev wlan0 set power_save off`, které systém Nerves nemá.
 */
#include <net/if.h>
#include <stdio.h>
#include <string.h>
#include <netlink/genl/genl.h>
#include <netlink/genl/ctrl.h>
#include <linux/nl80211.h>

static int ps_state = -1;

static int on_reply(struct nl_msg *msg, void *arg)
{
    (void)arg;
    struct nlattr *tb[NL80211_ATTR_MAX + 1];
    struct genlmsghdr *gh = nlmsg_data(nlmsg_hdr(msg));
    nla_parse(tb, NL80211_ATTR_MAX, genlmsg_attrdata(gh, 0), genlmsg_attrlen(gh, 0), NULL);
    if (tb[NL80211_ATTR_PS_STATE])
        ps_state = nla_get_u32(tb[NL80211_ATTR_PS_STATE]);
    return NL_OK;
}

int main(int argc, char **argv)
{
    if (argc < 2 || argc > 3 || (argc == 3 && strcmp(argv[2], "on") && strcmp(argv[2], "off"))) {
        fprintf(stderr, "použití: %s <rozhraní> [on|off]\n", argv[0]);
        return 2;
    }
    unsigned ifindex = if_nametoindex(argv[1]);
    if (!ifindex) { fprintf(stderr, "rozhraní %s neexistuje\n", argv[1]); return 1; }

    struct nl_sock *sk = nl_socket_alloc();
    if (!sk || genl_connect(sk)) { fprintf(stderr, "netlink nedostupný\n"); return 1; }
    int family = genl_ctrl_resolve(sk, "nl80211");
    if (family < 0) { fprintf(stderr, "nl80211 nedostupné\n"); return 1; }

    int set = argc == 3;
    struct nl_msg *msg = nlmsg_alloc();
    genlmsg_put(msg, NL_AUTO_PORT, NL_AUTO_SEQ, family, 0, 0,
                set ? NL80211_CMD_SET_POWER_SAVE : NL80211_CMD_GET_POWER_SAVE, 0);
    nla_put_u32(msg, NL80211_ATTR_IFINDEX, ifindex);
    if (set)
        nla_put_u32(msg, NL80211_ATTR_PS_STATE,
                    strcmp(argv[2], "on") ? NL80211_PS_DISABLED : NL80211_PS_ENABLED);

    nl_socket_modify_cb(sk, NL_CB_VALID, NL_CB_CUSTOM, on_reply, NULL);
    int err = nl_send_auto(sk, msg);
    if (err >= 0) err = nl_wait_for_ack(sk);
    nlmsg_free(msg);
    nl_socket_free(sk);
    if (err < 0) { fprintf(stderr, "chyba: %s\n", nl_geterror(err)); return 1; }

    if (!set) printf("%s\n", ps_state == NL80211_PS_ENABLED ? "on" : ps_state == NL80211_PS_DISABLED ? "off" : "?");
    return 0;
}
