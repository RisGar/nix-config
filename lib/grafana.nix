{ lib, pkgs }:

# Builders for Grafana's file provisioning: dashboard panels, alert rules and the
# dashboard-directory plumbing. Shared by hosts/homelab/metrics (dashboards,
# homelab-wide alerts) and hosts/homelab/backup (backup dashboard and its alerts).
rec {
  refIds = [
    "A"
    "B"
    "C"
    "D"
  ];

  okFailedMappings = [
    {
      type = "value";
      options = {
        "0" = {
          text = "FAILED";
          color = "red";
          index = 0;
        };
        "1" = {
          text = "ok";
          color = "green";
          index = 1;
        };
      };
    }
  ];

  mkTargets =
    targets:
    lib.imap0 (i: t: {
      refId = lib.elemAt refIds i;
      inherit (t) expr;
      legendFormat = t.legend or "";
    }) targets;

  mkStat =
    {
      title,
      expr,
      x,
      y,
      w ? 6,
      unit ? "short",
      thresholds ? null,
      mappings ? null,
      noValue ? null,
    }:
    {
      type = "stat";
      inherit title;
      gridPos = {
        inherit x y w;
        h = 4;
      };
      targets = mkTargets [ { inherit expr; } ];
      options = {
        reduceOptions.calcs = [ "lastNotNull" ];
        colorMode = "value";
        graphMode = "none";
        justifyMode = "auto";
        orientation = "auto";
        textMode = "auto";
      };
      fieldConfig.defaults =
        {
          color.mode = "thresholds";
          inherit unit;
        }
        // lib.optionalAttrs (thresholds != null) {
          thresholds = {
            mode = "absolute";
            steps = thresholds;
          };
        }
        // lib.optionalAttrs (mappings != null) { inherit mappings; }
        // lib.optionalAttrs (noValue != null) { inherit noValue; };
    };

  mkTimeseries =
    {
      title,
      targets,
      y,
      x ? 0,
      w ? 24,
      h ? 7,
      unit ? "short",
      drawStyle ? "line",
      min ? null,
      max ? null,
    }:
    {
      type = "timeseries";
      inherit title;
      gridPos = { inherit x y w h; };
      targets = mkTargets targets;
      fieldConfig.defaults =
        {
          inherit unit;
          custom = {
            fillOpacity = 10;
            lineWidth = 1;
            showPoints = "never";
            inherit drawStyle;
          };
        }
        // lib.optionalAttrs (min != null) { inherit min; }
        // lib.optionalAttrs (max != null) { inherit max; };
    };

  # Dashboard attrsets -> a store directory of *.json files for Grafana's file
  # provider, plus the provider block that points at it.
  mkDashboardsDir =
    name: folder: dashboards:
    pkgs.runCommand name { } ''
      mkdir -p $out/${folder}
      ${lib.concatStrings (
        lib.mapAttrsToList (
          dashboardName: dashboard:
          "cp ${pkgs.writeText "${dashboardName}.json" (builtins.toJSON dashboard)} $out/${folder}/${dashboardName}.json\n"
        ) dashboards
      )}
    '';

  # `name` becomes the provider name; each dashboard's `uid`/`title` are used as
  # is, so two providers may hold dashboards with the same titles.
  #
  # `folder` puts the dashboards into that Grafana folder via
  # foldersFromFilesStructure. Alert rules must live in a folder and their file
  # provisioning creates it by name, so pointing the dashboards at the same name
  # reuses it instead of leaving an empty folder next to a General one.
  mkDashboardsProvisioning =
    {
      name,
      dashboards,
      folder ? null,
    }:
    {
      apiVersion = 1;
      providers = [
        {
          inherit name;
          type = "file";
          disableDeletion = false;
          allowUiUpdates = true;
          options =
            {
              path = mkDashboardsDir "grafana-dashboards-${name}" (if folder == null then "." else folder) dashboards;
            }
            // lib.optionalAttrs (folder != null) {
              foldersFromFilesStructure = true;
            };
        }
      ];
    };

  # Reduce + threshold alert rule, in the format Grafana's file provisioning
  # expects. `datasourceUid` must match the provisioned Prometheus datasource.
  mkRule =
    {
      uid,
      title,
      expr,
      op,
      threshold,
      summary,
      for ? "10m",
      severity ? "warning",
      noDataState ? "NoData",
      datasourceUid ? "prometheus",
    }:
    {
      inherit
        uid
        title
        for
        noDataState
        ;
      condition = "C";
      execErrState = "Error";
      labels.severity = severity;
      annotations.summary = summary;
      data = [
        {
          refId = "A";
          relativeTimeRange = {
            from = 600;
            to = 0;
          };
          inherit datasourceUid;
          model = {
            editorMode = "code";
            inherit expr;
            instant = true;
            intervalMs = 1000;
            maxDataPoints = 43200;
            range = false;
            refId = "A";
          };
        }
        {
          refId = "B";
          datasourceUid = "__expr__";
          model = {
            refId = "B";
            type = "reduce";
            expression = "A";
            reducer = "last";
            settings.mode = "";
          };
        }
        {
          refId = "C";
          datasourceUid = "__expr__";
          model = {
            refId = "C";
            type = "threshold";
            expression = "B";
            conditions = [
              {
                evaluator = {
                  params = [ threshold ];
                  type = op;
                };
                operator.type = "and";
                query.params = [ "B" ];
                reducer = {
                  type = "last";
                  params = [ ];
                };
                type = "query";
              }
            ];
          };
        }
      ];
    };
}
