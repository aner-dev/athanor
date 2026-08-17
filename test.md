
    priorityClassName: "infra-foundation"
      athanor.io/network-zone: "infra"
      athanor.io/network-zone: "infra" # Every Cilium resource lives in the infrastructure zone
      priorityClassName: "infra-foundation"
          athanor.io/network-zone: "infra"
        priorityClassName: "infra-foundation"
          athanor.io/network-zone: "infra"
        priorityClassName: "infra-operations"
            athanor.io/network-zone: "infra"
              priorityClassName: "infra-foundation" # Tied to the highest priority so the network data plane doesn't break
                athanor.io/network-zone: "infra"
              priorityClassName: "infra-foundation"
                athanor.io/network-zone: "infra"
                  athanor.io/network-zone: "infra"
