# AWS Bastion Hosts: Public SSH vs Private Systems Manager

Two ways to build a bastion host in AWS, side by side, both reaching the same
private Linux and Windows servers:

* **`bastion-public`**, the traditional one: a public IP, port 22 open to your
  address, and an SSH daemon.
* **`bastion-ssm`**, the private one: reached through **AWS Systems Manager**
  Session Manager.

**The private bastion gives you the same SSH and the same RDP, with none of the
things the first one needs:**

| | `bastion-public` | `bastion-ssm` |
|---|---|---|
| Public IP address | yes | **none** |
| Inbound security group rules | 1 | **0** |
| EC2 SSH key pair | yes | **none** |
| SSH daemon | running | **disabled** |
| Internet gateway route | yes | **none** |
| NAT gateway | none | **none** |
| SSH to `linux-server` | works | **works** |
| RDP to `windows-server` | works | **works** |

`validate.sh` prints this table from the live lab: every value is read from AWS
or measured, not typed in.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="architecture-dark.svg">
  <img alt="Two bastions reach the same two private servers. On top, an administrator opens SSH on port 22 through the internet gateway to bastion-public, which has a public IP and runs sshd. Underneath, the administrator connects to Systems Manager over HTTPS, and SSM Agent on bastion-ssm dials out to it through the ssm and ssmmessages VPC endpoints; that bastion has no public IP, no sshd and no inbound rules. Each bastion forwards TCP 22 to linux-server and TCP 3389 to windows-server." src="architecture-light.svg">
</picture>

Arrows point the way each connection is **opened**. Regenerate the
diagrams with `python3 -B make_diagram.py`.

## What a bastion host is, and why you'd use one

A bastion host (or jump box) is the one machine that can be reached from outside
a private network and can itself reach what is inside. You connect to the
bastion, and it passes your connection on.

* **The servers stay private.** `linux-server` and `windows-server` have no
  public IP and no internet route. Nobody can scan them.
* **One door to guard.** Access is allowed, removed and watched in one place.
* **Simple rules behind it.** The servers accept SSH or RDP from the bastions'
  security groups and nothing else.

The catch with the traditional kind is that the bastion itself faces the
internet. The Systems Manager kind removes that too.

## What it builds

Everything is in **us-east-1**, in one Availability Zone.

| Instance | OS and size | Private IP | Public IP | Key pair | IAM role |
|---|---|---|---|---|---|
| `bastion-public` | Amazon Linux 2023, t3.micro | 10.0.1.10 | Elastic IP | yes | none |
| `bastion-ssm` | Amazon Linux 2023, t3.micro | 10.0.2.10 | none | **none** | `AmazonSSMManagedInstanceCore` |
| `linux-server` | Amazon Linux 2023, t3.micro | 10.0.2.100 | none | yes | none |
| `windows-server` | Windows Server 2022 with Desktop Experience, t3.medium | 10.0.2.101 | none | yes (password) | none |

All four require IMDSv2 and have encrypted gp3 disks. AMIs are looked up at deploy
time.

| Network | |
|---|---|
| VPC | 10.0.0.0/16, DNS support and hostnames on |
| Public subnet | 10.0.1.0/24, default route to the internet gateway |
| Private subnet | 10.0.2.0/24, **local route only**, no NAT gateway |
| VPC endpoints | `ssm` (10.0.2.20) and `ssmmessages` (10.0.2.21), private DNS on |

### Security groups

| Group | Inbound | Outbound |
|---|---|---|
| `bastion-public-sg` | TCP 22 from your public IP /32 | 22 to `linux-server-sg`, 3389 to `windows-server-sg` |
| `bastion-ssm-sg` | **nothing** | 443 to `ssm-endpoint-sg`, 22 to `linux-server-sg`, 3389 to `windows-server-sg` |
| `linux-server-sg` | TCP 22 from each bastion's group | nothing |
| `windows-server-sg` | TCP 3389 from each bastion's group | nothing |
| `ssm-endpoint-sg` | TCP 443 from `bastion-ssm-sg` | nothing |

Security groups are stateful, so replies need no rule.

## The traditional public bastion

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="public-bastion-dark.svg">
  <img alt="An administrator opens SSH on port 22 through the internet gateway to bastion-public, which has a public IP and runs sshd. The bastion forwards TCP 22 to linux-server and TCP 3389 to windows-server in the private subnet." src="public-bastion-light.svg">
</picture>

1. Your machine opens SSH to the bastion's Elastic IP. The security group allows
   port 22 from your public address only.
2. You log in to the bastion with the **bastion's** key.
3. The bastion's SSH daemon opens a TCP connection to the server, port 22 or
   3389, and relays the bytes.
4. For Linux, SSH then logs in a **second** time, straight from your machine to
   `linux-server`, with the **server's** key. That is `ProxyJump`: both keys stay
   on your machine, and the bastion only sees encrypted traffic.

## The private Systems Manager bastion

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="ssm-bastion-dark.svg">
  <img alt="An administrator connects to AWS Systems Manager over HTTPS. Separately, SSM Agent on bastion-ssm opens an outbound HTTPS connection through the ssm and ssmmessages VPC endpoints to Systems Manager, which joins the two. The bastion forwards TCP 22 to linux-server and TCP 3389 to windows-server. Nothing connects in to the bastion, which has no public IP, no sshd and no inbound rules." src="ssm-bastion-light.svg">
</picture>

1. **SSM Agent** on the bastion opens an **outbound** HTTPS connection to Systems
   Manager and keeps it open. It goes through two VPC endpoints, `ssm` and
   `ssmmessages`, so it never needs the internet.
2. Your machine calls `ssm:StartSession` over HTTPS. **IAM** decides whether you
   may.
3. Systems Manager joins the two connections. **It never connects in to the
   bastion**, which is why the bastion needs no inbound rule.
4. The agent opens a TCP connection to the server and relays the bytes.

The session uses the document **`AWS-StartPortForwardingSessionToRemoteHost`**:
"listen on this local port, and have that instance connect to this host and port".
The servers don't need SSM Agent, an IAM role or a route to Systems Manager. To
them it's a TCP connection from 10.0.2.10.

### How can it forward SSH with its own SSH daemon turned off?

Because the bastion never handles SSH. Its agent opens an ordinary TCP socket to
10.0.2.100 port 22 and copies bytes in both directions. The SSH **client** is on
your machine, and the SSH **server** is `linux-server`. The encryption, the host
key check and the key login all happen between those two.

An SSH daemon on `bastion-ssm` would only matter if you wanted to SSH **to**
`bastion-ssm`. The same agent forwards RDP, and nobody expects the bastion to run
an RDP server for that.

## The proof: who does the server think you are?

Both demos run the same four commands on `linux-server`. `$SSH_CONNECTION` begins
with the address the server saw the connection come from. This is from a real run:

```
Through bastion-public:
  hostname              linux-server
  hostname -I           10.0.2.100
  whoami                ec2-user
  $SSH_CONNECTION       10.0.1.10 33056 10.0.2.100 22

  linux-server sees this connection coming from 10.0.1.10

Through bastion-ssm:
  hostname              linux-server
  hostname -I           10.0.2.100
  whoami                ec2-user
  $SSH_CONNECTION       10.0.2.10 44608 10.0.2.100 22

  linux-server sees this connection coming from 10.0.2.10
```

One server, one user, two different front doors.

## Comparison

| | Public SSH bastion | Private SSM bastion |
|---|---|---|
| Public IP | Required | None |
| Inbound firewall rules | TCP 22 from every administrator's address | None |
| Authentication | SSH key on the bastion, then the server's own login | IAM (SSO and MFA work), then the server's own login |
| IAM integration | None: whoever holds the key gets in | `ssm:StartSession`, scoped by instance, tag or document |
| SSH keys | One for the bastion, one for the Linux server | None for the bastion, one for the Linux server |
| Internet connectivity | Internet gateway and public subnet | None in the VPC, with the endpoints. Your own machine still needs to reach AWS |
| Audit | `sshd` logs on the bastion, which you collect yourself | CloudTrail records who started each session, to which host and port |
| Client software | Any SSH client | AWS CLI and the Session Manager plugin, plus an SSH client for Linux |
| Operational overhead | Rotate keys, track administrators' addresses, patch an internet-facing host | Manage IAM policies, keep the agent current, patch a private host |
| Cost, bastion only | About $0.016 an hour | About $0.031 an hour, two thirds of it the two endpoints |

### What gets logged, and what doesn't

**Port forwarding sessions have no content logging.** Session Manager can record
shell sessions to S3 or CloudWatch Logs, but not port forwarding: it only carries
bytes, already encrypted by SSH or RDP. CloudTrail tells you **who** opened a
tunnel, **when**, and **to which host and port**. It can't tell you what they did.

The servers see every administrator as the bastion's address, too. So
**auditing on the destination is still necessary** with either bastion: `auditd`
or shell logging on Linux, the Security event log on Windows, and a named account
per person instead of the shared `ec2-user` and `Administrator` this lab uses.

## Prerequisites

* [Terraform](https://developer.hashicorp.com/terraform/install) 1.5 or
  newer.
* The [AWS CLI](https://docs.aws.amazon.com/cli/latest/userguide/getting-started-install.html),
  signed in to an account that can create VPCs, EC2 instances and IAM roles.
  Everything goes in us-east-1.
* The [Session Manager plugin](https://docs.aws.amazon.com/systems-manager/latest/userguide/session-manager-working-with-install-plugin.html).
* `ssh`, `ssh-keygen`, `curl` and `python3`.
* A Remote Desktop client for the Windows desktop: `mstsc` on Windows, Windows
  App on macOS, `xfreerdp` on Linux.

## Download

```bash
git clone https://github.com/mamonaco1973/aws-bastion-hosts.git
cd aws-bastion-hosts
```

## Deploy

```bash
./apply.sh
```

`apply.sh` runs `check_env.sh`, generates three SSH key pairs in `keys/`, builds
everything with Terraform, then runs `validate.sh`. **It takes about 6 minutes**:
2 to build, the rest waiting for the instances to pass their status checks.

**The keys:** Terraform reads only the `.pub` files, so no private key is ever in
AWS or in Terraform state. `keys/` is git-ignored.

**Port 22 on `bastion-public` is open only to the machine that ran `apply.sh`**
(it looks up its own public IP). If your IP changes, run `./apply.sh` again to
update that one rule. `bastion-ssm` doesn't care what your address is.

## Validate

`validate.sh` runs from the machine that built the lab and connects through both
bastions. Real output from the finished lab, with the public IP replaced:

```
============================================================
AWS Bastion Hosts Lab - Validation Output
============================================================

 1. All four instances running, status checks ok          PASS  (4 of 4)
 2. Only bastion-public has a public IP                   PASS
 3. bastion-ssm has zero inbound security group rules     PASS  (0 rules)
 4. bastion-ssm is online in Systems Manager              PASS  (agent 3.3.5828.0)
 5. The other three are not managed by Systems Manager    PASS
 6. SSH daemon on bastion-ssm is stopped and disabled     PASS  (inactive, masked)
 7. bastion-ssm can't reach the internet                  PASS
 8. Both VPC endpoints are available                      PASS  (ssm, ssmmessages)
 9. Private subnet has no internet route, VPC has no NAT  PASS  (local route only)
10. SSH to linux-server through bastion-public            PASS
11. SSH to linux-server through bastion-ssm               PASS
12. linux-server saw two different bastion addresses      PASS  (10.0.1.10, 10.0.2.10)
13. RDP TCP connectivity through bastion-public           PASS  (127.0.0.1:13389)
14. RDP TCP connectivity through bastion-ssm              PASS  (127.0.0.1:23389)
15. Both RDP tunnels open at once, on localhost only      PASS

Through bastion-public:
  hostname              linux-server
  hostname -I           10.0.2.100
  whoami                ec2-user
  $SSH_CONNECTION       10.0.1.10 33056 10.0.2.100 22

  linux-server sees this connection coming from 10.0.1.10

Through bastion-ssm:
  hostname              linux-server
  hostname -I           10.0.2.100
  whoami                ec2-user
  $SSH_CONNECTION       10.0.2.10 44608 10.0.2.100 22

  linux-server sees this connection coming from 10.0.2.10

                                bastion-public      bastion-ssm
  ----------------------------  ------------------  ------------------
  Public IP address             203.0.113.10         none
  Inbound SG rules              1                   0
  EC2 SSH key pair              yes                 none
  SSH daemon                    active              inactive
  Internet gateway route        yes                 none
  NAT gateway                   none                none
  SSH to linux-server           works               works
  RDP port, windows-server      works               works

RDP here means Windows answered the RDP handshake through the tunnel, not that
anyone logged in. For a desktop, run demo2 or demo4 and connect.

============================================================
PASS: all 15 checks passed.
============================================================
```

**The RDP checks test TCP connectivity, not a login.** A tunnel's local port
accepts connections even when nothing is at the far end, so an open port proves
nothing. The script sends the first packet of the RDP handshake and checks that
Windows answers. For a real desktop login, use demo 2 or demo 4.

## Try it: the four demonstrations

The scripts read every ID and address from Terraform outputs. There's nothing to
edit.

| | Through `bastion-public` | Through `bastion-ssm` |
|---|---|---|
| **SSH to Linux** | `./demo1-public-ssh.sh` | `./demo3-ssm-ssh.sh` |
| **RDP to Windows** | `./demo2-public-rdp.sh`, then `127.0.0.1:13389` | `./demo4-ssm-rdp.sh`, then `127.0.0.1:23389` |

Every listener is on 127.0.0.1 only, so nobody else on your network can use your
tunnel. Both RDP tunnels can be open at once.

### Demo 1: SSH through the public bastion

```bash
./demo1-public-ssh.sh
```

It shows both logins, each with its own local key, then opens a shell. (Add
`--no-shell` to skip the shell.) Real output, with the public IP replaced:

```
============================================================

Demo 1 - SSH through the PUBLIC bastion (ProxyJump)

============================================================



  ssh -J bastion-public (203.0.113.10) linux-server (10.0.2.100)



Two logins, two local keys:



  Server accepts key: keys/bastion-public ED25519 SHA256:7rVm0dWC0c3fCh71is8F1dRIqqXdFBTYc2dJQX/1Rps

  Authenticated to 203.0.113.10 ([203.0.113.10]:22) using "publickey".

  Server accepts key: keys/linux-server ED25519 SHA256:CaGopwMR/9JOKQEGnGW5mEpg2J+pia8DLCES4vW/IoA

  Authenticated to 10.0.2.100 (via proxy) using "publickey".



  hostname              linux-server

  hostname -I           10.0.2.100

  whoami                ec2-user

  $SSH_CONNECTION       10.0.1.10 38522 10.0.2.100 22



  linux-server sees this connection coming from 10.0.1.10
```

### Demo 2: RDP through the public bastion

```bash
./demo2-public-rdp.sh
```

This is an SSH local port forward. Leave it running and connect Remote Desktop to
**127.0.0.1:13389**.

### Demo 3: SSH through the SSM bastion

```bash
./demo3-ssm-ssh.sh
```

It opens the tunnel on 127.0.0.1:2222, logs in through it, and ends the SSM
session when you leave the shell. There is only one login this time, because the
bastion has no SSH to log in to. The host key is the same as in demo 1, because
it's the same server.

```
============================================================

Demo 3 - SSH through the PRIVATE SSM bastion

============================================================



  aws ssm start-session --target i-0a226b317460b76d3

    --document-name AWS-StartPortForwardingSessionToRemoteHost

    --parameters host=10.0.2.100,portNumber=22,localPortNumber=2222



Tunnel is up:  127.0.0.1:2222  ->  10.0.2.100:22



One login, one local key. The bastion has no SSH to log in to:



  Server accepts key: keys/linux-server ED25519 SHA256:CaGopwMR/9JOKQEGnGW5mEpg2J+pia8DLCES4vW/IoA

  Authenticated to 127.0.0.1 ([127.0.0.1]:2222) using "publickey".



  hostname              linux-server

  hostname -I           10.0.2.100

  whoami                ec2-user

  $SSH_CONNECTION       10.0.2.10 33782 10.0.2.100 22



  linux-server sees this connection coming from 10.0.2.10
```

### Demo 4: RDP through the SSM bastion

```bash
./demo4-ssm-rdp.sh
```

Leave it running and connect Remote Desktop to **127.0.0.1:23389**.

```
============================================================

Demo 4 - RDP through the PRIVATE SSM bastion

============================================================



  aws ssm start-session --target i-0a226b317460b76d3

    --document-name AWS-StartPortForwardingSessionToRemoteHost

    --parameters host=10.0.2.101,portNumber=3389,localPortNumber=23389



  Tunnel is up:  127.0.0.1:23389  ->  10.0.2.101:3389
```

### The Windows password

```bash
./get_password.sh
```

EC2 encrypts the Administrator password with the `windows-server` public key. The
script fetches it and decrypts it on your machine with the private key. It goes to
the screen only, never to a file or Terraform state. Sign in as **Administrator**.
The certificate warning is expected: Windows makes its own RDP certificate.

### Both desktops

These are real logins, one through each tunnel. It's the same Windows session both
times; `netstat` shows the connection arriving from a different bastion.

| Through `bastion-public` (from 10.0.1.10) | Through `bastion-ssm` (from 10.0.2.10) |
|---|---|
| ![Windows desktop with PowerShell showing hostname WINDOWS-SERVER and an RDP connection from 10.0.1.10](screenshots/rdp-public.png) | ![The same Windows desktop with an RDP connection from 10.0.2.10](screenshots/rdp-ssm.png) |

Both **tunnels** stay open together, but Windows gives `Administrator` one desktop
session. Signing in through the second tunnel moves that session over and
disconnects the first window.

## Teardown

```bash
./destroy.sh
```

Terraform removes everything, the Elastic IP and VPC endpoints included. The
script then checks AWS for anything still tagged `Lab=aws-bastion-hosts`, and
deletes the generated keys. It takes about 4 minutes, mostly the endpoints.

## Cost

About **$0.12 an hour**, or **$89 a month** if you leave it running (730 hours).
These are us-east-1 list prices from December 2026.

| Item | Per hour | Per month |
|---|---|---|
| 3 × t3.micro Linux, $0.0104 each | $0.0312 | $22.78 |
| t3.medium Windows, license included | $0.0600 | $43.80 |
| Public IPv4 address (the Elastic IP) | $0.0050 | $3.65 |
| 2 × interface VPC endpoint, one AZ, $0.01 each | $0.0200 | $14.60 |
| 54 GB of gp3 disk, $0.08 per GB-month | $0.0059 | $4.32 |
| **Total** | **$0.1221** | **$89.15** |

The endpoints also charge $0.01 per GB. Session Manager itself is free for EC2
instances.

The private bastion costs more than the public one here because of its endpoints.
In a VPC that already has them, the extra cost is zero.

## Files

| File | What it does |
|---|---|
| `check_env.sh` | Checks the tools and the AWS login |
| `apply.sh` | Makes the SSH keys, builds the lab, runs `validate.sh` |
| `validate.sh` | Tests both bastions end to end and prints the comparison |
| `destroy.sh` | Tears it all down and checks for leftovers |
| `demo1-public-ssh.sh` | SSH to Linux through the public bastion |
| `demo2-public-rdp.sh` | RDP to Windows through the public bastion |
| `demo3-ssm-ssh.sh` | SSH to Linux through the SSM bastion |
| `demo4-ssm-rdp.sh` | RDP to Windows through the SSM bastion |
| `get_password.sh` | Decrypts and prints the Windows Administrator password |
| `lab-common.sh` | Terraform outputs, SSH keys and config, starting and stopping tunnels |
| `01-bastions/main.tf` | Provider, your address, the fixed private IPs |
| `01-bastions/networking.tf` | VPC, both subnets, internet gateway, route tables |
| `01-bastions/security_groups.tf` | One security group per instance, one for the endpoints |
| `01-bastions/endpoints.tf` | The `ssm` and `ssmmessages` VPC endpoints |
| `01-bastions/roles.tf` | The role and instance profile for `bastion-ssm` |
| `01-bastions/keys.tf` | EC2 key pairs, from the public keys |
| `01-bastions/bastions.tf` | Both bastions and the Elastic IP |
| `01-bastions/servers.tf` | The private Linux and Windows servers |
| `01-bastions/scripts/` | First-boot scripts. None of them needs the internet |
| `make_diagram.py` | Draws the diagrams |

## Troubleshooting

| Symptom | Cause and fix |
|---|---|
| SSH to `bastion-public` times out | Your public IP has changed since the build. Run `./apply.sh` again. A VPN or mobile network can do this mid-session. |
| `SessionManagerPlugin is not found` | Install the [plugin](https://docs.aws.amazon.com/systems-manager/latest/userguide/session-manager-working-with-install-plugin.html). |
| `TargetNotConnected` | `bastion-ssm` isn't online in Systems Manager yet. Give it a minute or two after boot, then check that both endpoints are `available`. |
| `AccessDeniedException` on `StartSession` | Your IAM identity needs `ssm:StartSession` on the instance **and** on the document `AWS-StartPortForwardingSessionToRemoteHost`. |
| `Local port ... is already in use` | Another copy of the demo is running. Close it with Ctrl+C. |
| The tunnel opens but RDP doesn't answer | Windows is still starting. It restarts once on first boot to take its new name. |
| An SSM tunnel closes when idle | Session Manager ends idle sessions after 20 minutes by default. Run the demo again, or raise the limit in Session Manager's preferences. |
| `ExpiredToken` | Your AWS login has expired. Sign in again. |

## Notes

* **No `ec2messages` endpoint.** Older guides list three endpoints. SSM Agent
  3.3.40 and newer uses `ssmmessages` for everything, so two are enough.
* **The endpoints have fixed addresses.** Otherwise AWS could give one of them
  10.0.2.10, .100 or .101, and an instance would fail to launch.
* **Windows needs an RSA key.** The other two keys are ed25519, but EC2 can only
  encrypt a Windows password with RSA.
* **OpenSSH 10 warns about post-quantum key exchange** when it connects to Amazon
  Linux 2023, whose SSH server doesn't offer it yet. The generated SSH config
  turns that one warning off to keep the demos readable.
